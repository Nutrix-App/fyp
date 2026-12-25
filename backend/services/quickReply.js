// NutriBot's fast path: messages people send all the time are understood
// here by plain code, so they get an answer without waiting for Gemini.
//   - greetings and thanks           -> a short template
//   - "aaj ka workout"               -> today's plan (chatService.workoutReply)
//   - "aaj kaisa raha"               -> today's logged meals vs the goal
//   - "lunch mein 2 roti add karo"   -> the same meal offer Gemini's path gives
// Anything this code is not sure about returns null and goes to Gemini as
// before, so a wrong guess here only ever costs speed, never a wrong answer.
const { NUMBER_WORDS } = require('./mealLogChat');

const URDU_SCRIPT = /[\u0600-\u06FF]/;

/// Lower case, punctuation turned into spaces (fractions and "/" kept).
const normalize = (message) =>
  String(message || '')
    .toLowerCase()
    .replace(/[’`]/g, "'")
    .replace(/[^a-z0-9\u0600-\u06FF½¼¾./'\s]/g, ' ')
    .replace(/(^|\s)[./]+(?=\s|$)/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();

// --- Greetings and thanks --------------------------------------------------

const SALAM = /^(as+alam+u? ?o? ?alaikum|as+ala+m+ ?u? ?alaikum|assalamualaikum|asalamualaikum|salam|salaam|slam|aoa|a o a)$/;
const HELLO = /^(hi+|hello+|helo|hey+|hiya|good (morning|afternoon|evening))$/;
const THANKS = /^(thanks?|thank (you|u)|thanku|thankyou|thx|ty|shukriya|shukria|shukrya|jazakallah|jazak allah|bohat shukriya|thanks a lot)$/;
const CALLS = /\b(nutribot|bot|yaar|yar|ji|jee|dear|bhai|so much|a lot|bohat|bahut)\b/g;

/// 'salam' | 'hello' | 'thanks' when the whole message is only that.
const greetingKind = (text) => {
  const bare = text.replace(CALLS, ' ').replace(/\s+/g, ' ').trim();
  if (SALAM.test(bare)) return 'salam';
  if (HELLO.test(bare)) return 'hello';
  if (THANKS.test(bare)) return 'thanks';
  return null;
};

const greetingReply = (kind) => {
  if (kind === 'salam') {
    return 'Wa Alaikum Assalam! Batayein kya madad karoon? Aaj ka hisaab pooch sakte hain, kisi khane ki calories, ya jo khaya hai bata dein, main add kar doon.';
  }
  if (kind === 'thanks') return "You're welcome! Anything else, just ask.";
  return "Hi! What can I help with? Ask how today is going, look up a food, or tell me what you ate and I'll add it.";
};

// --- Today's workout ---------------------------------------------------------

const TODAY = /\b(aaj|aj|today|todays|today's|abhi)\b/;
const WORKOUT = /\b(workouts?|exercises?|exercize|warzish|varzish|kasrat)\b/;
// "aaj exercise se kitni calories burn hui" is not "which exercises today".
const NOT_WORKOUT_PLAN = /\b(calories?|kcal|burn|burned|burnt|weight|wazan|safe|good for|benefits?|fayda)\b/;

// --- Today's progress --------------------------------------------------------

const TODAY_PROGRESS = [
  /\b(aaj|aj)( ka| mera)?( din)? (kaisa|kesa|kaise|kese|kaisi) (raha|rha|gaya|gya|tha|hai|ja raha|jaa raha)\b/,
  /\bhow (did|was|is|has) (my )?(day|today)\b/,
  /\bhow('s| is) (my )?(day|today) (going|looking)\b/,
  /\bhow am i doing( today)?$/,
  /\b(aaj|aj|today)( maine| mene| i| main| mein| me)? (kitni|kitne|how many|how much) (calories|calorie|kcal)\b/,
  /\bhow many (calories|kcal) (have i|did i)( had| eaten| eat| taken| take)? today\b/,
  /\b(today's|todays|aaj ki|aaj ka|aj ki|aj ka) (summary|total|progress|hisaab|hisab|report)\b/,
  /\b(aaj|aj) (kya|kia) (khaya|khaaya|khayi|khaye)\b/,
  /\bwhat (did|have) i (eat|eaten) today\b/,
];

const fmt = (n) => Math.round(n).toLocaleString('en-US');

const MEAL_ORDER = ['breakfast', 'lunch', 'dinner', 'snack'];

/// [summary]: chatService.getMealLogSummary for today. [goals]:
/// healthMetrics.goalsForUser (null when setup is unfinished).
const todaySummaryReply = (summary, goals, lang) => {
  const en = lang === 'en';
  if (!summary.mealCount) {
    return en
      ? "You haven't logged anything today yet. Tell me what you ate, for example 2 roti and 1 katori daal for lunch, and I'll add it."
      : 'Aaj abhi tak kuch log nahi hua. Jo khaya hai bata dein, jaise lunch mein 2 roti aur 1 katori daal, main add kar doon.';
  }
  const t = summary.totals;
  const count = summary.mealCount;
  const foods = [...summary.meals]
    .sort((a, b) => MEAL_ORDER.indexOf(a.mealType) - MEAL_ORDER.indexOf(b.mealType))
    .slice(0, 4)
    .map((m) => `${m.dishName} (${m.mealType})`);
  const more = count > foods.length ? (en ? ' and more' : ' waghera') : '';
  const joined = foods.length > 1
    ? `${foods.slice(0, -1).join(', ')}${en ? ' and ' : ' aur '}${foods[foods.length - 1]}`
    : foods[0];
  const macros = `protein ${fmt(t.protein)} g, carbs ${fmt(t.carbs)} g, fats ${fmt(t.fats)} g`;

  let sentence = en
    ? `So far today you've logged ${count} ${count === 1 ? 'item' : 'items'}, ${joined}${more}, about ${fmt(t.calories)} kcal in all (${macros}).`
    : `Aaj ab tak ${count} ${count === 1 ? 'cheez log hui hai' : 'cheezein log hui hain'}, ${joined}${more}, kul taqreeban ${fmt(t.calories)} kcal (${macros}).`;

  if (goals && goals.calorieGoal) {
    const left = goals.calorieGoal - t.calories;
    if (left >= 0) {
      sentence += en
        ? ` Your goal is ${fmt(goals.calorieGoal)} kcal, so about ${fmt(left)} kcal are left.`
        : ` Aap ka goal ${fmt(goals.calorieGoal)} kcal hai, to taqreeban ${fmt(left)} kcal baaki hain.`;
    } else {
      sentence += en
        ? ` That's about ${fmt(-left)} kcal over your ${fmt(goals.calorieGoal)} kcal goal.`
        : ` Yeh aap ke ${fmt(goals.calorieGoal)} kcal goal se taqreeban ${fmt(-left)} kcal zyada hai.`;
    }
  }
  return sentence;
};

// --- "Lunch mein 2 roti add karo" -------------------------------------------

// The words that make it an order to save. "daal" alone is lentils, so only
// "daal do"/"daal dein" count as the verb.
const ADD_VERB = /\b(add|log|save|enter)\b|\b(daal|dal|likh) (do|dein|den|dijiye|dijie)\b|\bdaldo\b|\bshamil\b/;
const NOT_WORDS = /\b(mat|na|nahi|nahin|don'?t|dont|not|no|remove|delete|hata|hatao|nikal|nikalo)\b/;
const QUESTION_WORDS = /\b(kya|kia|kitni|kitne|kitna|how|what|which|should|can|kaise|kese|kyun|why)\b/;

const VERB_TAIL = /\b(?:add|log|save|enter|shamil|daldo|(?:daal|dal|likh)(?=\s+(?:do|dein|den|dijiye|dijie)\b))\b(?:\s+(?:kar|kr|karo|kro|kardo|krdo|kar do|kr do|kar dein|kardein|kar den|kar dijiye|karein|krein|karna|krna|do|dein|den|dijiye|dijie|it|this|them|these|please|plz|pls|kijiye|kijie|ho|hoga|karo na|kar do na))*\b/g;

const MEAL_WORDS = [
  ['breakfast', /\b(breakfast|nashta|nashtay|nashte|nashtey|subah ka khana)\b/],
  ['lunch', /\b(lunch|dopahar ka khana|dopehar ka khana)\b/],
  ['dinner', /\b(dinner|raat ka khana|rat ka khana)\b/],
  ['snack', /\b(snacks?)\b/],
];
const MEAL_PHRASE = new RegExp(
  '\\b(?:to|in|into|for|at)?\\s*(?:my|mere|meri|mera)?\\s*' +
    '(?:breakfast|nashta|nashtay|nashte|nashtey|subah ka khana|lunch|dopahar ka khana|dopehar ka khana|dinner|raat ka khana|rat ka khana|snacks?)' +
    '(?:\\s+(?:mein|me|main|men|mai|ke liye|k liye|ka|ki|ke|for|time|wala|wali))*\\b',
  'g'
);

// Words around the food that are not part of its name.
const FILLER = new Set([
  'please', 'plz', 'pls', 'yaar', 'yar', 'nutribot', 'bot', 'ji', 'jee', 'i', 'ate', 'had', 'have',
  'eaten', 'khaya', 'khaaya', 'khayi', 'khaye', 'khai', 'maine', 'mene', 'main', 'ne', 'aaj', 'aj',
  'today', 'abhi', 'bhi', 'also', 'just', 'mera', 'meri', 'mere', 'my', 'to', 'in', 'for', 'me',
  'mein', 'men', 'ko', 'hai', 'tha', 'thi', 'the', 'kar', 'karo', 'kardo', 'dein', 'it',
  'some', 'of', 'liye',
]);
const trimFiller = (words) => {
  let a = 0;
  let b = words.length;
  while (a < b && FILLER.has(words[a])) a += 1;
  while (b > a && FILLER.has(words[b - 1])) b -= 1;
  return words.slice(a, b);
};

const UNIT_TOKEN = [
  ['g', /^(g|gm|gms|gr|grm|grams?|gram)$/],
  ['kg', /^(kg|kgs|kilo|kilos)$/],
  ['piece', /^(pieces?|pcs?|pc|adad|nag)$/],
  ['katori', /^(katori|katoriyan|katoree|katory|bowls?)$/],
  ['plate', /^(plates?|plait|plet)$/],
  ['chamach', /^(chamach|chamche|chamchay|chamcha|spoons?|tablespoons?|teaspoons?|tbsp|tsp)$/],
  ['cup', /^(cups?|kap|cupp)$/],
  ['glass', /^(glass|glasses|glas|gilas|gilaas|galas)$/],
  ['ml', /^(ml|mls|millilit(?:er|re)s?)$/],
  ['l', /^(l|ltr|lit(?:er|re)s?)$/],
];

// "1 bara glass", "2 chhoti roti": a size word before the unit or the food
// (groundItems reads the size from the message itself).
const SIZE_WORD = /^(small|medium|large|big|chhota|chota|chhoti|choti|chhote|chote|bara|bada|bari|badi|baray|bare|darmiyana|darmiyani|regular|normal)$/;
const unitOf = (word) => {
  const hit = UNIT_TOKEN.find(([, re]) => re.test(word));
  return hit ? hit[0] : null;
};

const FRACTION = { '½': 0.5, '¼': 0.25, '¾': 0.75, '1/2': 0.5, '1/4': 0.25, '3/4': 0.75 };

// "2", "1.5", "½", "1½", "200g" -> { value, unit? }.
const numberToken = (word) => {
  if (FRACTION[word] !== undefined) return { value: FRACTION[word] };
  const mixed = word.match(/^(\d+)(½|¼|¾)$/);
  if (mixed) return { value: Number(mixed[1]) + FRACTION[mixed[2]] };
  const glued = word.match(/^(\d+(?:\.\d+)?)([a-z]+)$/);
  if (glued && unitOf(glued[2])) return { value: Number(glued[1]), unit: unitOf(glued[2]) };
  if (/^\d+(?:\.\d+)?$/.test(word)) return { value: Number(word) };
  return null;
};

// Number words from the shared list (single words only; "do" is 2 here
// because the verb "kar do" has already been cut off).
const WORD_NUMBER = new Map([['do', 2]]);
for (const [value, words] of NUMBER_WORDS) {
  for (const w of words) if (/^[a-z]+$/.test(w)) WORD_NUMBER.set(w, value);
}
WORD_NUMBER.delete('a');
WORD_NUMBER.delete('an');
WORD_NUMBER.delete('single');
// "pao bhaji", "paav": bread, not a quarter.
WORD_NUMBER.delete('pao');
WORD_NUMBER.delete('paav');

/// Reads an amount at the start of [words]: "2", "do", "200 g", "aadhi
/// plate", "1 plate ka". Returns { quantity, unit, rest } (nulls if none).
const leadingAmount = (words) => {
  let i = 0;
  let quantity = null;
  let unit = null;
  const num = words[0] !== undefined ? numberToken(words[0]) : null;
  if (num) {
    quantity = num.value;
    unit = num.unit || null;
    i = 1;
  } else if (WORD_NUMBER.has(words[0])) {
    quantity = WORD_NUMBER.get(words[0]);
    i = 1;
  }
  if (words[i] !== undefined && SIZE_WORD.test(words[i])) i += 1;
  if (!unit && words[i] !== undefined && unitOf(words[i])) {
    unit = unitOf(words[i]);
    i += 1;
  }
  if (unit && ['ka', 'ki', 'ke', 'of'].includes(words[i])) i += 1;
  return { quantity, unit, rest: words.slice(i) };
};

/// "biryani 1 plate" / "biryani aadhi plate": the amount after the food.
const trailingAmount = (words) => {
  for (let k = Math.max(0, words.length - 2); k < words.length; k += 1) {
    const tail = leadingAmount(words.slice(k));
    if ((tail.quantity || tail.unit) && !tail.rest.length && k > 0) {
      return { quantity: tail.quantity, unit: tail.unit, rest: words.slice(0, k) };
    }
  }
  return { quantity: null, unit: null, rest: words };
};

/// The foods and amounts in a "save this" message, or null when this code
/// can't read it with confidence (Urdu script, a question, no foods...).
const parseMealMessage = (message) => {
  if (URDU_SCRIPT.test(String(message || ''))) return null;
  if (/\?/.test(String(message || ''))) return null;
  const text = normalize(message);
  if (!ADD_VERB.test(text) || NOT_WORDS.test(text) || QUESTION_WORDS.test(text)) return null;

  const meal = MEAL_WORDS.find(([, re]) => re.test(text));
  const body = text.replace(VERB_TAIL, ' ').replace(MEAL_PHRASE, ' ').replace(/\s+/g, ' ').trim();

  const parts = body
    // "omelette ke saath ek paratha" is two foods, like "aur".
    .split(/\s*(?:,|&|\+|\band\b|\baur\b|\bplus\b|\bor\b|\bwith\b|(?:\b(?:ke|ki|ky|kay)\s+)?\b(?:saath|sath)\b)\s*/)
    .map((p) => p.trim())
    .filter(Boolean);
  if (!parts.length || parts.length > 6) return null;

  const items = [];
  for (const part of parts) {
    const words = trimFiller(part.split(' '));
    let { quantity, unit, rest } = leadingAmount(words);
    if (!quantity && !unit) ({ quantity, unit, rest } = trailingAmount(words));
    const name = trimFiller(rest).join(' ');
    if (!name || !/[a-z]/.test(name) || name.split(' ').length > 5) return null;
    if (unit === 'kg' || unit === 'l') {
      unit = unit === 'kg' ? 'g' : 'ml';
      quantity = quantity ? quantity * 1000 : null;
    }
    items.push({ name, quantity, unit });
  }
  return { items, mealType: meal ? meal[0] : null };
};

/// What the fast path can do with [message]:
///   { kind: 'greeting', greeting } | { kind: 'workout' } | { kind: 'today' }
///   | { kind: 'meal', items, mealType } | null (ask Gemini).
/// For 'meal' the caller still has to find every food in the list.
const quickIntent = (message) => {
  const raw = String(message || '');
  const text = normalize(raw);
  if (!text) return null;

  const greeting = greetingKind(text);
  if (greeting) return { kind: 'greeting', greeting };

  if (!URDU_SCRIPT.test(raw)) {
    if (TODAY.test(text) && WORKOUT.test(text) && !NOT_WORKOUT_PLAN.test(text)) return { kind: 'workout' };
    if (TODAY_PROGRESS.some((re) => re.test(text)) && !ADD_VERB.test(text)) return { kind: 'today' };
  }

  const meal = parseMealMessage(raw);
  if (meal) return { kind: 'meal', ...meal };
  return null;
};

module.exports = { quickIntent, parseMealMessage, greetingReply, todaySummaryReply, normalize };
