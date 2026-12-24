// NutriBot "add this to my lunch": Gemini only extracts the foods and amounts.
// Matching them to the food list, the grams and calories, the question shown
// and the saving are plain code, and nothing is saved until the user says yes.
const MealLog = require('../models/MealLog');
const { searchManualFoods } = require('../utils/foodSearch');
const { plateInKatori, dishes } = require('../data/portionUnits.json');
const { SIZES, piecesFor, whichRotiOptions, sizeSaid } = require('../utils/breadPieces');
const { servingsFor, gramsForMl } = require('../utils/drinkServings');
const whichFood = require('../utils/whichFood');
const ManualFood = require('../models/ManualFood');

const MEAL_TYPES = ['breakfast', 'lunch', 'dinner', 'snack'];
const UNITS = ['g', 'piece', 'katori', 'plate', 'chamach', 'cup', 'glass', 'ml'];
const MAX_ITEMS = 10;
const MAX_GRAMS = 3000;
const MAX_AMOUNT = 20;

const round1 = (v) => Math.round(v * 10) / 10;

// Which meal the user named, in English, Roman Urdu or Urdu script. The app
// never picks one for them (not even from the time of day): with none named,
// the chat asks, with a button for each meal.
const MEAL_SAID = [
  ['breakfast', /\b(breakfast|nashta|nashtay|nashte|nashtey|nashtah|subah)\b|ناشت|صبح/i],
  ['lunch', /\b(lunch|dopahar|dopehar|dupehar|dopher)\b|دوپہر|لنچ/i],
  ['dinner', /\b(dinner|raat|rat ka khana|shaam ka khana|sham ka khana)\b|رات|ڈنر/i],
  ['snack', /\b(snacks?|snak|snax)\b|سنیک|اسنیک/i],
];
const mealTypesSaid = (text) => MEAL_SAID.filter(([, re]) => re.test(String(text || ''))).map(([meal]) => meal);

/// The meal to use: the classifier's, but only if the user named it.
const groundMealType = (mealType, said) => {
  if (typeof said !== 'string') return MEAL_TYPES.includes(mealType) ? mealType : null;
  const named = mealTypesSaid(said);
  if (MEAL_TYPES.includes(mealType) && named.includes(mealType)) return mealType;
  return named.length === 1 ? named[0] : null;
};

/// The meal for a new offer. A meal named in this message wins; else one
/// named earlier in the same request ([flow]: the user's messages since the
/// chat started asking about this food, and the offer being corrected).
/// A meal from an earlier, finished request is never reused.
const pickMealType = (mealType, message, flow) =>
  mealTypesSaid(message).length ? groundMealType(mealType, message) : groundMealType(mealType, flow || '');

// What the classifier returned, with anything unexpected dropped.
const cleanItems = (raw) =>
  (Array.isArray(raw) ? raw : [])
    .filter((i) => i && typeof i.name === 'string' && i.name.trim())
    .slice(0, MAX_ITEMS)
    .map((i) => ({
      name: i.name.trim().slice(0, 80),
      quantity: Number.isFinite(Number(i.quantity)) && Number(i.quantity) > 0 ? Number(i.quantity) : null,
      unit: UNITS.includes(i.unit) ? i.unit : null,
      // bread, cup or glass: small / medium / large
      size: SIZES.includes(i.size) ? i.size : null,
    }));

// --- Only amounts the user really said -----------------------------------
// Gemini is told never to guess an amount, but it sometimes fills in
// "1 plate" anyway. An amount or unit that isn't in the user's own words is
// dropped, so the chat asks instead of logging a guess.

// Urdu letters are not \w, so word edges are spaces or the ends of the text.
const urduWord = (w) => `(?<![\\u0600-\\u06FF])${w}(?![\\u0600-\\u06FF])`;

const UNIT_SAID = {
  g: new RegExp(`\\d\\s*(g|gm|gms|gr|grm|kg)\\b|\\b(gra+ms?|grams?|kilos?|kg)\\b|${urduWord('گرام')}|${urduWord('کلو')}`, 'i'),
  piece: new RegExp(`\\b(pieces?|pcs?|peeces?|adad|nag)\\b|${urduWord('پیس')}|${urduWord('عدد')}`, 'i'),
  katori: new RegExp(`katori|katoree|katory|\\bbowls?\\b|${urduWord('کٹوری')}|${urduWord('کٹوریاں')}`, 'i'),
  plate: new RegExp(`\\b(plates?|plait|plet|pleat)\\b|${urduWord('پلیٹ')}|${urduWord('پلیٹیں')}`, 'i'),
  chamach: new RegExp(`chamach|chamcha|chammach|chamchay|\\b(table|tea)?spoons?\\b|${urduWord('چمچ')}|${urduWord('چمچے')}`, 'i'),
  cup: new RegExp(`\\b(cups?|kap|cupp)\\b|${urduWord('کپ')}`, 'i'),
  glass: new RegExp(`\\b(glass|glasses|glas|gilas|gilaas|galas)\\b|${urduWord('گلاس')}`, 'i'),
  ml: new RegExp(`\\d\\s*(ml|l|ltr)\\b|\\b(ml|mls|millilit(er|re)s?|lit(er|re)s?|ltr)\\b|${urduWord('ملی')}|${urduWord('لیٹر')}`, 'i'),
};

// Spoken numbers. "do" (2) is also the verb in "add kar do", so it only
// counts when more words follow and it doesn't come after a verb.
const NOT_VERB = '(?<!\\b(?:kar|kr|karo|kro|de|le|bata|batao|rakh|dal|daal|likh|save)\\s)';
const URDU_NOT_VERB = '(?<!(?:کر|دے|لے|ڈال|رکھ|لکھ)\\s)';
const NUMBER_WORDS = [
  [0.25, ['quarter', 'paav', 'pao'], ['پاؤ']],
  [0.5, ['half', 'aadha', 'aadhi', 'aadhe', 'adha', 'adhi', 'adhe', 'aada', 'aadi'], ['آدھا', 'آدھی', 'آدھے']],
  [0.75, ['pauna', 'pauni', 'three quarters?'], ['پونا', 'پونی']],
  [1, ['ek', 'aik', 'ik', 'one', 'single', 'an?'], ['ایک']],
  [1.25, ['sawa'], ['سوا']],
  [1.5, ['dedh', 'derh', 'one and a half'], ['ڈیڑھ']],
  [2, ['two', 'double'], []], // do / دو: see quantitySaid
  [2.5, ['dhai', 'dhaai', 'two and a half'], ['ڈھائی']],
  [3, ['teen', 'tin', 'three'], ['تین']],
  [4, ['char', 'chaar', 'four'], ['چار']],
  [5, ['panch', 'paanch', 'five'], ['پانچ']],
  [6, ['chhe', 'chay', 'six'], ['چھ']],
  [7, ['saat', 'seven'], ['سات']],
  [8, ['aath', 'eight'], ['آٹھ']],
  [9, ['nau', 'nine'], ['نو']],
  [10, ['das', 'ten'], ['دس']],
];

const URDU_DIGITS = '۰۱۲۳۴۵۶۷۸۹';
const toUrduDigits = (text) => text.replace(/\d/g, (d) => URDU_DIGITS[d]);
const escape = (text) => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

const quantitySaid = (quantity, unit, said) => {
  // "aadha kilo" -> 500 g: a kilo said with any number is enough.
  if (unit === 'g' && /\b(kilos?|kg)\b|کلو/i.test(said) && /\d|[۰-۹]|\b(aadha|half|ek|one|dedh|do|two)\b/i.test(said)) {
    return true;
  }
  // "1 liter" -> 1000 ml, "aadha liter" -> 500 ml.
  if (unit === 'ml' && /\d\s*(l|ltr)\b|\blit(er|re)s?\b|\bltr\b|لیٹر/i.test(said) && /\d|[۰-۹]|\b(aadha|half|ek|one|dedh|do|two)\b/i.test(said)) {
    return true;
  }
  const forms = [String(quantity)];
  if (!Number.isInteger(quantity)) forms.push(String(quantity).replace(/^0/, '')); // ".5"
  const fraction = { 0.5: ['1/2', '½'], 0.25: ['1/4', '¼'], 0.75: ['3/4', '¾'] }[quantity % 1];
  if (fraction) for (const f of fraction) forms.push(Math.floor(quantity) ? `${Math.floor(quantity)}${f}` : f);
  for (const form of forms) {
    for (const f of [form, toUrduDigits(form)]) {
      if (new RegExp(`(?<![\\d.۰-۹])${escape(f)}(?![\\d۰-۹])`).test(said)) return true;
    }
  }
  if (quantity === 2) {
    if (new RegExp(`${NOT_VERB}\\bdo\\b(?=\\s+\\S)`, 'i').test(said)) return true;
    if (new RegExp(`${URDU_NOT_VERB}(?<![\\u0600-\\u06FF])دو(?=\\s+\\S)`).test(said)) return true;
  }
  const words = NUMBER_WORDS.find(([value]) => value === quantity);
  if (!words) return false;
  return (
    words[1].some((w) => new RegExp(`\\b${w}\\b`, 'i').test(said)) ||
    words[2].some((w) => new RegExp(urduWord(w)).test(said))
  );
};

/// Keeps only the amount and unit found in what the user said ([said]: their
/// recent messages). Without [said] the items are kept as they are.
const groundItems = (items, said) => {
  if (typeof said !== 'string') return items;
  return items.map((i) => {
    const unit = i.unit && UNIT_SAID[i.unit].test(said) ? i.unit : null;
    const quantity = i.quantity && quantitySaid(i.quantity, i.unit, said) ? i.quantity : null;
    // A bread's size only if the user said one (else medium, shown in the offer).
    const size = sizeSaid(said) || null;
    return { ...i, unit, quantity, size };
  });
};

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
  // "chai" is doodh wali chai, "paani" is water; "juice" (several kinds) is
  // asked about later, the first kind stands in until then.
  const plain = whichFood.defaultFor(name) || (whichFood.whichGroupFor(name) && whichFood.optionsFor(whichFood.whichGroupFor(name))[0].dishName);
  if (plain) {
    const food = await ManualFood.findOne({ dishName: plain }).lean();
    if (food) return food;
  }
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

const MAX_ML = 5000;

// One extracted item -> { item } ready to log, or { problem }. An item may
// carry the list's exact dishName (a roti or drink picked from the buttons).
const resolveItem = async ({ name, dishName, quantity, unit, size }) => {
  const food = dishName ? await ManualFood.findOne({ dishName }).lean() : await findFood(name);
  if (!food) return { problem: { type: 'unknown', name: name || dishName } };

  const dish = food.nutrixKey ? dishes[food.nutrixKey] : null;
  const pieces = dish ? null : piecesFor(food);
  const drink = dish || pieces ? null : servingsFor(food);
  // A drink: its own container first ("glass" for lassi), but a cup or a
  // glass is the same 250 ml, so either is fine.
  const containers = drink ? (drink.container === 'cup' ? ['cup', 'glass'] : ['glass', 'cup']) : [];
  const choices = pieces ? ['piece', 'g'] : drink ? [...containers, 'ml', 'g'] : unitChoices(dish);
  // "2 gulab jamun" / "2 roti" / "2 chai" have no unit: pieces, or cups/glasses.
  const counted = pieces || (dish && dish.portionType === 'pieces');
  const used = unit || (counted && quantity ? 'piece' : drink && quantity ? drink.container : null);
  // Just "roti" / "juice": which one? (Asked once the amount is known.)
  const plainGroup = !dishName && whichFood.whichGroupFor(name);
  const group = plainGroup && (plainGroup !== 'roti' || (pieces && pieces.group === 'roti')) ? plainGroup : null;
  const amountNeeded = () => ({
    problem: {
      type: 'amount',
      // The user's own word until the kind is known ("Juice kitna tha?").
      name: group ? `${name.trim().charAt(0).toUpperCase()}${name.trim().slice(1)}` : food.urduName,
      choices,
      word: pieces && pieces.word,
      container: drink && drink.container,
    },
  });
  if (!used || !choices.includes(used)) return amountNeeded();
  // "plate biryani" is one plate; "gulab jamun" alone says nothing about how many.
  if (used === 'piece' && !quantity) return amountNeeded();

  if (group) return { problem: { type: 'which', group, name } };

  let grams;
  let ml = null;
  const breadSize = pieces && used === 'piece' ? size || 'medium' : null;
  const drinkSize = drink && containers.includes(used) ? size || 'medium' : null;
  if (used === 'g') {
    if (!quantity || quantity > MAX_GRAMS) return amountNeeded();
    grams = quantity;
  } else if (used === 'ml') {
    if (!quantity || quantity > MAX_ML) return amountNeeded();
    ml = quantity;
    grams = gramsForMl(drink, ml);
  } else if (drinkSize) {
    const amount = quantity || 1;
    if (amount > MAX_AMOUNT) return amountNeeded();
    grams = amount * drink[drinkSize];
  } else {
    const amount = quantity || 1;
    if (amount > MAX_AMOUNT) return amountNeeded();
    const each = breadSize
      ? pieces[breadSize]
      : used === 'plate'
        ? dish.unitsG.katori * plateInKatori
        : dish.unitsG[used];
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
      portionType: breadSize ? 'pieces' : drinkSize ? 'drink' : dish && used !== 'g' ? dish.portionType : null,
      unit: (dish || breadSize || drinkSize) && used !== 'g' ? used : null,
      amount: (dish || breadSize || drinkSize) && used !== 'g' ? quantity || 1 : null,
      size: breadSize || drinkSize,
      ml,
    },
  };
};

const UNIT_WORDS = { g: 'grams', piece: 'piece', katori: 'katori', plate: 'plate', chamach: 'chamach', cup: 'cup', glass: 'glass' };
const PLURAL = { piece: 'pieces', cup: 'cups', glass: 'glasses' };

const unitWord = (unit, amount) => (amount > 1 && PLURAL[unit] ? PLURAL[unit] : UNIT_WORDS[unit]);

/// 0.5 -> "½", 1.5 -> "1½".
const FRACTIONS = { 0.25: '¼', 0.5: '½', 0.75: '¾' };
const amountText = (amount) => {
  const whole = Math.floor(amount);
  const part = FRACTIONS[Math.round((amount - whole) * 100) / 100];
  if (!part) return String(round1(amount));
  return whole ? `${whole}${part}` : part;
};

/// "2 pieces Gulab Jamun" / "½ plate Biryani" / "150 g Daal Mash" /
/// "2 medium Roti" (bread: the size instead of "pieces") / "1 glass Meethi
/// Lassi" (a medium glass; "1 large glass" otherwise) / "250 ml Juice".
const itemAmount = (i) => {
  if (i.size && (i.unit === 'cup' || i.unit === 'glass')) {
    const sized = i.size === 'medium' ? '' : `${i.size} `;
    return `${amountText(i.amount)} ${sized}${unitWord(i.unit, i.amount)} ${i.label}`;
  }
  if (i.size) return `${amountText(i.amount)} ${i.size} ${i.label}`;
  if (i.ml) return `${i.ml} ml ${i.label}`;
  return i.unit ? `${amountText(i.amount)} ${unitWord(i.unit, i.amount)} ${i.label}` : `${i.grams} g ${i.label}`;
};

const totalOf = (pending) => Math.round(pending.items.reduce((sum, i) => sum + i.calories, 0));

// Plain, friendly text: the chat shows no bold, and quotes or dashes read
// like a form (see utils/plainReply.js).
// The app shows "Haan, add karo" / "Nahi" buttons under this (see
// confirmChoices in chatService); typing haan or nahi works too.
const itemLines = (pending) =>
  pending.items.map((i) => `• ${itemAmount(i)} (${i.grams} g), ${Math.round(i.calories)} kcal`).join('\n');

// No meal named: ask which one (the app shows a button for each).
const askMealType = (pending, lang) => {
  const total = totalOf(pending);
  return lang === 'en'
    ? `Which meal should I add this to?\n${itemLines(pending)}\nAbout ${total} kcal in all.`
    : `Yeh kis meal mein add karoon?\n${itemLines(pending)}\nKul taqreeban ${total} kcal.`;
};

const listMeal = (pending, lang) => {
  if (!pending.mealType) return askMealType(pending, lang);
  const total = totalOf(pending);
  const meal = pending.mealType;
  const lines = itemLines(pending);
  return lang === 'en'
    ? `Should I add this to your ${meal}?\n${lines}\nAbout ${total} kcal in all.`
    : `${meal.charAt(0).toUpperCase()}${meal.slice(1)} mein yeh add kar doon?\n${lines}\nKul taqreeban ${total} kcal.`;
};

// The question for a missing amount, with examples in the dish's own units.
const problemLine = (p, lang) => {
  if (p.type === 'unknown') {
    return lang === 'en' ? `• I couldn't find ${p.name} in the food list.` : `• ${p.name} food list mein nahi mila.`;
  }
  const en = lang === 'en';
  if (p.choices.includes('plate')) {
    return en
      ? `• How much ${p.name}? For example 1 plate, half a plate, 1 katori, or in grams.`
      : `• ${p.name} kitna tha? Jaise 1 plate, aadhi plate, 1 katori, ya grams mein.`;
  }
  if (p.container) {
    const c = p.container;
    return en
      ? `• How much ${p.name}? For example 1 ${c}, a small or large ${c}, or in ml.`
      : `• ${p.name} kitna tha? Jaise 1 ${c}, chhota ya bara ${c}, ya ml mein.`;
  }
  if (p.word) {
    return en
      ? `• How many ${p.name}? For example 2 ${p.word}, small, medium or large, or in grams.`
      : `• ${p.name} kitni thin? Jaise 2 ${p.word}, small, medium ya large, ya grams mein.`;
  }
  if (p.choices.includes('piece')) {
    return en
      ? `• How many ${p.name}? For example 2 pieces, or in grams.`
      : `• ${p.name} kitne pieces the? Jaise 2 pieces, ya grams mein.`;
  }
  if (p.choices.includes('chamach')) {
    return en
      ? `• How much ${p.name}? For example 1 chamach, or in grams.`
      : `• ${p.name} kitne chamach the? Jaise 1 chamach, ya grams mein.`;
  }
  return en
    ? `• How much ${p.name}? Tell me in grams, for example 150 grams.`
    : `• ${p.name} kitna tha? Grams mein bata dein, jaise 150 grams.`;
};

// "Which roti?": a button for each roti in the list.
const whichRotiQuestion = (lang) => whichFood.questionFor('roti', lang);

/// The reply to a "log this food" message. `pendingMeal` is null when
/// something is missing: nothing is offered until every item is clear.
/// `pendingChoice` is set when the chat asks which roti (the request is kept
/// and finished with the roti picked, see chooseRoti). [prepared]: items and
/// meal are already checked (that second step).
const proposeMeal = async ({ items, mealType, lang, said, message, flow, prepared = false }) => {
  const cleaned = prepared ? items : groundItems(cleanItems(items), said);
  const meal = prepared
    ? (MEAL_TYPES.includes(mealType) ? mealType : null)
    : typeof message === 'string'
      ? pickMealType(mealType, message, flow)
      : groundMealType(mealType, said);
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
  const which = problems.filter((p) => p.type === 'which');
  if (which.length && which.length === problems.length) {
    const index = results.findIndex((r) => r.problem && r.problem.type === 'which');
    const { group } = results[index].problem;
    return {
      reply: whichFood.questionFor(group, lang),
      pendingMeal: null,
      pendingChoice: { kind: group, index, items: cleaned, mealType: meal, language: lang },
    };
  }
  if (problems.length) {
    problems.splice(0, problems.length, ...problems.filter((p) => p.type !== 'which'));
    const head = lang === 'en' ? 'I just need a little more before I add it.' : 'Add karne se pehle thora sa aur bata dein.';
    return { reply: `${head}\n${problems.map((p) => problemLine(p, lang)).join('\n')}`, pendingMeal: null };
  }

  const pendingMeal = {
    // Null when the user didn't name the meal: listMeal then asks which.
    mealType: meal,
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
        ? {
            portionType: i.portionType,
            confirmedPortion: { unit: i.unit, amount: i.amount, grams: i.grams, ...(i.size ? { size: i.size } : {}) },
          }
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

/// The answer to "which roti?" / "which juice?": the request is finished
/// with the food picked.
const chooseRoti = (choice, dishName) =>
  proposeMeal({
    items: choice.items.map((it, i) => (i === choice.index ? { ...it, dishName } : it)),
    mealType: choice.mealType,
    lang: choice.language || 'roman',
    prepared: true,
  });

module.exports = {
  proposeMeal,
  chooseRoti,
  whichRotiQuestion,
  whichRotiOptions,
  saveMeal,
  savedMessage,
  listMeal,
  askMealType,
  mealTypesSaid,
  groundMealType,
  pickMealType,
  MEAL_TYPES,
  cleanItems,
  groundItems,
  findFood,
  NUMBER_WORDS,
};
