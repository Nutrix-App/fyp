// NutriBot "add this to my lunch": Gemini only extracts the foods and amounts.
// Matching them to the food list, the grams and calories, the question shown
// and the saving are plain code, and nothing is saved until the user says yes.
const MealLog = require('../models/MealLog');
const { searchManualFoods } = require('../utils/foodSearch');
const { PKT_OFFSET_MS } = require('../utils/pktDate');
const { plateInKatori, dishes } = require('../data/portionUnits.json');

const MEAL_TYPES = ['breakfast', 'lunch', 'dinner', 'snack'];
const UNITS = ['g', 'piece', 'katori', 'plate', 'chamach'];
const MAX_ITEMS = 10;
const MAX_GRAMS = 3000;
const MAX_AMOUNT = 20;

const round1 = (v) => Math.round(v * 10) / 10;

// Same time-of-day slots as Manual Log (frontend/lib/utils/meal_slot.dart).
const mealTypeForNow = (now = new Date()) => {
  const h = new Date(now.getTime() + PKT_OFFSET_MS).getUTCHours();
  if (h >= 4 && h < 11) return 'breakfast';
  if (h >= 11 && h < 16) return 'lunch';
  if (h >= 16 && h < 22) return 'dinner';
  return 'snack';
};

// What the classifier returned, with anything unexpected dropped.
const cleanItems = (raw) =>
  (Array.isArray(raw) ? raw : [])
    .filter((i) => i && typeof i.name === 'string' && i.name.trim())
    .slice(0, MAX_ITEMS)
    .map((i) => ({
      name: i.name.trim().slice(0, 80),
      quantity: Number.isFinite(Number(i.quantity)) && Number(i.quantity) > 0 ? Number(i.quantity) : null,
      unit: UNITS.includes(i.unit) ? i.unit : null,
    }));

const unitChoices = (dish) => {
  if (!dish) return ['g'];
  if (dish.portionType === 'pieces') return ['piece', 'g'];
  if (dish.portionType === 'chamach') return ['chamach', 'g'];
  return ['katori', 'plate', 'g'];
};

// Words people add that the list's name doesn't have ("chicken biryani" is
// listed as "Biryani"). Only tried when the full name finds nothing.
const EXTRA_WORDS = /\b(chicken|plain|desi|homemade)\b/gi;

// "boiled eggs" -> "boiled egg", "rotiyan"/"parathas" -> "roti"/"paratha".
const singular = (name) => name.replace(/\b(\w{3,}?)(?:iyan|s)\b/gi, (m, stem) => (/iyan$/i.test(m) ? `${stem}i` : stem));

const findFood = async (name) => {
  const one = singular(name);
  for (const attempt of one === name ? [name] : [name, one]) {
    const [food] = await searchManualFoods(attempt, { limit: 1, allWords: true });
    if (food) return food;
  }
  const shorter = one.replace(EXTRA_WORDS, '').trim();
  if (!shorter || shorter === name) return null;
  const [match] = await searchManualFoods(shorter, { limit: 1 });
  return match && match.urduName.toLowerCase() === shorter.toLowerCase() ? match : null;
};

// One extracted item -> { item } ready to log, or { problem }.
const resolveItem = async ({ name, quantity, unit }) => {
  const food = await findFood(name);
  if (!food) return { problem: { type: 'unknown', name } };

  const dish = food.nutrixKey ? dishes[food.nutrixKey] : null;
  const choices = unitChoices(dish);
  // "2 gulab jamun" has no unit: it can only mean pieces.
  const used = unit || (dish && dish.portionType === 'pieces' ? 'piece' : null);
  const amountNeeded = () => ({ problem: { type: 'amount', name: food.urduName, choices } });
  if (!used || !choices.includes(used)) return amountNeeded();

  let grams;
  if (used === 'g') {
    if (!quantity || quantity > MAX_GRAMS) return amountNeeded();
    grams = quantity;
  } else {
    const amount = quantity || 1;
    if (amount > MAX_AMOUNT) return amountNeeded();
    const each = used === 'plate' ? dish.unitsG.katori * plateInKatori : dish.unitsG[used];
    grams = amount * each;
  }
  grams = round1(grams);

  const per = dish ? dish.per100g : food;
  const factor = grams / 100;
  return {
    item: {
      foodId: food._id,
      dishName: food.dishName,
      label: food.urduName,
      grams,
      calories: round1(per.calories * factor),
      protein: round1(per.protein * factor),
      carbs: round1(per.carbs * factor),
      fats: round1(per.fats * factor),
      portionType: dish && used !== 'g' ? dish.portionType : null,
      unit: dish && used !== 'g' ? used : null,
      amount: dish && used !== 'g' ? quantity || 1 : null,
    },
  };
};

const UNIT_WORDS = { g: 'grams', piece: 'piece', katori: 'katori', plate: 'plate', chamach: 'chamach' };

const unitWord = (unit, amount) => (unit === 'piece' && amount !== 1 ? 'pieces' : UNIT_WORDS[unit]);

/// "2 pieces Gulab Jamun" / "150 g Daal Mash".
const itemAmount = (i) => (i.unit ? `${i.amount} ${unitWord(i.unit, i.amount)} ${i.label}` : `${i.grams} g ${i.label}`);

const totalOf = (pending) => Math.round(pending.items.reduce((sum, i) => sum + i.calories, 0));

// Plain, friendly text: the chat shows no bold, and quotes or dashes read
// like a form (see utils/plainReply.js).
// The app shows "Haan, add karo" / "Nahi" buttons under this (see
// confirmChoices in chatService); typing haan or nahi works too.
const listMeal = (pending, lang) => {
  const total = totalOf(pending);
  const meal = pending.mealType;
  const lines = pending.items.map((i) => `• ${itemAmount(i)} (${i.grams} g), ${Math.round(i.calories)} kcal`).join('\n');
  return lang === 'en'
    ? `Should I add this to your ${meal}?\n${lines}\nAbout ${total} kcal in all.`
    : `${meal.charAt(0).toUpperCase()}${meal.slice(1)} mein yeh add kar doon?\n${lines}\nKul taqreeban ${total} kcal.`;
};

const problemLine = (p, lang) => {
  if (p.type === 'unknown') {
    return lang === 'en' ? `• I couldn't find ${p.name} in the food list.` : `• ${p.name} food list mein nahi mila.`;
  }
  const choices = p.choices.map((c) => UNIT_WORDS[c]).join(lang === 'en' ? ' or ' : ' ya ');
  return lang === 'en' ? `• How much ${p.name}? Tell me in ${choices}.` : `• ${p.name} kitna tha? ${choices} mein bata dein.`;
};

/// The reply to a "log this food" message. `pendingMeal` is null when
/// something is missing: nothing is offered until every item is clear.
const proposeMeal = async ({ items, mealType, lang, now }) => {
  const cleaned = cleanItems(items);
  if (!cleaned.length) {
    return {
      reply:
        lang === 'en'
          ? 'Which food should I add, and how much? For example, 200 grams daal for lunch.'
          : 'Kaunsa khana add karoon, aur kitna? Jaise lunch mein 200 grams daal.',
      pendingMeal: null,
    };
  }

  const results = await Promise.all(cleaned.map(resolveItem));
  const problems = results.filter((r) => r.problem).map((r) => r.problem);
  if (problems.length) {
    const head = lang === 'en' ? 'I just need a little more before I add it.' : 'Add karne se pehle thora sa aur bata dein.';
    return { reply: `${head}\n${problems.map((p) => problemLine(p, lang)).join('\n')}`, pendingMeal: null };
  }

  const pendingMeal = {
    mealType: MEAL_TYPES.includes(mealType) ? mealType : mealTypeForNow(now),
    language: lang,
    items: results.map((r) => r.item),
  };
  return { reply: listMeal(pendingMeal, lang), pendingMeal };
};

const saveMeal = (userId, pending) =>
  MealLog.insertMany(
    pending.items.map((i) => ({
      userId,
      dishName: i.dishName,
      estimatedGrams: i.grams,
      calories: i.calories,
      protein: i.protein,
      carbs: i.carbs,
      fats: i.fats,
      mealType: pending.mealType,
      entryMethod: 'manual',
      foodId: i.foodId,
      ...(i.unit
        ? { portionType: i.portionType, confirmedPortion: { unit: i.unit, amount: i.amount, grams: i.grams } }
        : {}),
    }))
  );

const savedMessage = (pending, lang) => {
  const what = pending.items.map(itemAmount).join(lang === 'en' ? ' and ' : ' aur ');
  const total = totalOf(pending);
  return lang === 'en'
    ? `Done! I've added ${what} (${total} kcal) to your ${pending.mealType}.`
    : `Ho gaya! ${what} (${total} kcal) aap ke ${pending.mealType} mein add kar diya.`;
};

module.exports = { proposeMeal, saveMeal, savedMessage, listMeal, mealTypeForNow, cleanItems };
