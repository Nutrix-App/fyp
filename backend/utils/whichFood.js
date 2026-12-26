// Plain food words that don't name one food in the list. Some have a clear
// everyday meaning (chai = doodh wali chai, paani = water): that food is used.
// Others come in several kinds (roti, juice, lassi, cold drink, coffee,
// shake): the chat asks which one, with a button for each.
// Options and defaults: data/breadPieces.json and data/drinkServings.json.
const bread = require('./breadPieces');
const { generic } = require('../data/drinkServings.json');
const daal = require('../data/daalServings.json');

const DEFAULT_WORDS = [
  ['chai', /^(chai|chae|chaye|chaai|chay|tea|چائے|چاۓ|چاے)$/i],
  ['milk', /^(milk|doodh|dudh|دودھ)$/i],
  ['water', /^(water|paani|pani|panee|پانی)$/i],
  ['coke', /^(coke|coca cola|coca-cola|cocacola|کوک)$/i],
];

// A plain paratha / puri ("paratha", "sada paratha", "simple puri"): the
// plain one, not the first match in the list (that was "Dal paratha" and
// "Bhel puri"). A kind they name ("aloo paratha") is searched as usual.
const PLAIN_WORD = '(?:(?:sada|saada|sadah|simple|plain|normal|سادہ|سادا)\\s+)?';
const BREAD_DEFAULTS = [
  ['Plain parantha/paratha', new RegExp(`^${PLAIN_WORD}(?:paratha|parathas|parathay|parathe|parantha|paranthas|pratha|prantha|پراٹھا|پراٹھے)$`, 'i')],
  ['Poori', new RegExp(`^${PLAIN_WORD}(?:puri|puris|poori|pooris|puriyan|pooriyan|پوری|پوریاں)$`, 'i')],
];

const WHICH_WORDS = [
  ['juice', /^(juices?|jus|joos|fresh juice|fruit juice|جوس)$/i],
  ['lassi', /^(lassi|lasi|لسی)$/i],
  ['cold_drink', /^(cold drinks?|cold-drinks?|soft drinks?|fizzy drinks?|کولڈ ڈرنک)$/i],
  ['coffee', /^(coffee|cofee|kafi|کافی)$/i],
  ['shake', /^(shakes?|milk ?shakes?|شیک)$/i],
  ['daal', /^(daal|dal|dhal|daalein|daalain|dalen|lentils?|دال|دالیں)$/i],
];

// Words in a reply that pick one option ("makki wali", "namkeen").
const MANGO = /mango|\baam\b|(?<![\u0600-\u06FF])آم(?![\u0600-\u06FF])/i;
const PICK_WORDS = {
  'Orange Juice (fresh)': /orange|malta|santra|sangtara|مالٹ|سنگتر|اورنج/i,
  'Kinnow Juice (fresh)': /kinn?ow|kino\b|کینو/i,
  'Mango Juice (fresh)': MANGO,
  'Apple Juice (unsweetened)': /apple|saib|\bseb\b|سیب/i,
  'Pomegranate Juice (fresh)': /anaa?r|pomegranate|انار/i,
  'Mixed Fruit Juice': /\bmix(ed)?\b|مکس/i,
  'Sweet Lassi / Meethi Lassi': /meethi|meeti|mithi|\bsweet\b|میٹھی/i,
  'Salted Lassi / Namkeen Lassi': /namkeen|namkin|salted|salty|نمکین/i,
  'Plain Lassi (unsweetened)': /saadi|\bsadi\b|plain|simple|unsweetened|سادی|سادہ/i,
  'Mango Lassi': MANGO,
  'Coca-Cola Classic': /coke|coca|کوک/i,
  Pepsi: /pepsi|پیپسی/i,
  Sprite: /sprite|سپرائٹ/i,
  '7UP': /7\s?up|seven\s?up|سیون اپ/i,
  'Mountain Dew': /\bdew\b|mountain|ڈیو/i,
  'Doodh Coffee (milk coffee, sweetened)': /doodh|dudh|\bmilk\b|دودھ/i,
  'Black Coffee / Instant Coffee (no sugar)': /black|بلیک|کالی/i,
  'Cold Coffee': /\bcold\b|thandi|\biced\b|ٹھنڈی/i,
  'Cappuccino (unsweetened)': /cap+uc+h?ino|کیپو/i,
  'Latte (unsweetened)': /latte|لاٹے/i,
  'Mango Shake (milkshake)': MANGO,
  'Banana Shake (milkshake)': /banana|kela|kele|کیل/i,
  'Chocolate Shake (milkshake)': /chocolate|choco|چاکلیٹ/i,
  'Whole masoor (Masoor ki dal)': /masoo?r|masur|مسور/i,
  'Washed moong dal (Dhuli moong ki dal)': /moong|mung|مونگ/i,
  'Split bengal gram dal (Channa dal)': /chann?a|chane|chanay|چنا|چنے/i,
  'Daal Mash': /\bmaa?sh\b|urad|ماش/i,
  'Mixed dal': /\bmix(ed)?\b|مکس/i,
};

const clean = (name) => String(name || '').trim().replace(/\s+/g, ' ');

/// The list's dishName a plain word means ("chai" -> Pakistani Chai), else
/// null. A roti named by its kind in any spelling ("bajre ki roti", "makai
/// roti") is that roti.
const defaultFor = (name) => {
  const hit = DEFAULT_WORDS.find(([, re]) => re.test(clean(name)));
  if (hit) return generic.defaults[hit[0]];
  const breadHit = BREAD_DEFAULTS.find(([, re]) => re.test(clean(name)));
  if (breadHit) return breadHit[0];
  if (/roti|روٹی/i.test(name)) {
    const roti = bread.pickRoti(name);
    if (roti) return roti.dishName;
  }
  return null;
};

/// The kind of food to ask about ('roti', 'juice', ...) for a plain word, else null.
const whichGroupFor = (name) => {
  if (bread.isGenericRoti(name)) return 'roti';
  const hit = WHICH_WORDS.find(([, re]) => re.test(clean(name)));
  return hit ? hit[0] : null;
};

/// [{ dishName, label }] for the buttons.
const optionsFor = (group) => {
  if (group === 'roti') return bread.whichRotiOptions();
  if (group === 'daal') return daal.options;
  return generic.which[group].options;
};

const questionFor = (group, lang) => {
  if (group === 'roti') return lang === 'en' ? 'Which roti was it?' : 'Kaun si roti thi?';
  if (group === 'daal') return daal.question[lang === 'en' ? 'en' : 'roman'];
  return generic.which[group].question[lang === 'en' ? 'en' : 'roman'];
};

/// The option a reply names (a button or typed), else null (none or several).
const pickOption = (group, message) => {
  if (group === 'roti') return bread.pickRoti(message);
  const text = clean(message).toLowerCase();
  const options = optionsFor(group);
  const exact = options.find((o) => o.label.toLowerCase() === text);
  if (exact) return exact;
  const hits = options.filter((o) => text.includes(o.label.toLowerCase()) || (PICK_WORDS[o.dishName] || /$^/).test(message));
  return hits.length === 1 ? hits[0] : null;
};

/// Every question the chat can ask here (keeps a meal request open).
const allQuestions = () =>
  ['roti', 'daal', ...Object.keys(generic.which)].flatMap((g) => [questionFor(g, 'roman'), questionFor(g, 'en')]);

/// A katori's grams for a daal from the "which daal?" list (not a photo dish), else null.
const katoriFor = (food) =>
  food && daal.options.some((o) => o.dishName === food.dishName) && !food.nutrixKey ? daal.katoriG : null;

module.exports = { katoriFor, defaultFor, whichGroupFor, optionsFor, questionFor, pickOption, allQuestions };
