// Counting bread: "2 roti", "1 large naan". The food list has per-100 g values
// only, so one piece's grams (small / medium / large) come from
// data/breadPieces.json: USDA FoodData Central by kind of bread, and for 13
// breads their own sizes from roti-nutrition-small-medium-large.csv.
const data = require('../data/breadPieces.json');

const SIZES = ['small', 'medium', 'large'];

/// { group, word, small, medium, large } for a bread in the list, else null.
const piecesFor = (food) => {
  const own = food && data.foodSizes[food.dishName];
  if (own) return { group: own.group, word: own.word, ...own.sizes };
  const group = food && data.foods[food.dishName];
  if (!group) return null;
  const { word, sizes } = data.groups[group];
  return { group, word, ...sizes };
};

// Just "roti" or "chapati" (not "makki ki roti"): the chat asks which one.
const GENERIC_ROTI = /^(roti|rotis|rotiyan|rotian|chapati|chapatis|chapatti|chappati|chapathi|phulka|phulkay|phulke|روٹی|روٹیاں|چپاتی|پھلکا)$/i;
const isGenericRoti = (name) => GENERIC_ROTI.test(String(name || '').trim());

// Words that pick one roti from the "which roti?" buttons, typed or tapped.
const ROTI_WORDS = {
  'Chapati/Roti': /gandum|gehun|gehoon|wheat|atta|aata|chapati|chapatti|phulka|sadi|saadi|plain|گندم|آٹ|سادی|چپاتی/i,
  'Makki ki roti': /makki|makai|makkai|corn|maize|مکئ|مکی/i,
  'Bajra ki roti': /bajra|bajre|baajra|millet|باجر/i,
  'Jowar ki roti': /jowar|jawar|juar|sorghum|جوار/i,
  'Tandoori roti': /tandoor|تندور/i,
  'Rumali roti': /rumali|roomali|رومالی/i,
  'Missi Roti': /missi|مسی/i,
  'Soya roti': /soya|soy|سویا/i,
  'Paushtik roti': /paushtik|پوشٹک/i,
};

const whichRotiOptions = () => data.whichRoti.options;

/// The roti a reply to "which roti?" names, else null (none or several).
const pickRoti = (message) => {
  const text = String(message || '');
  const hits = whichRotiOptions().filter(
    (o) => text.toLowerCase().includes(o.label.toLowerCase()) || (ROTI_WORDS[o.dishName] || /$^/).test(text)
  );
  return hits.length === 1 ? hits[0] : null;
};

// The size the user said, if any; else medium is used (and shown).
const SIZE_SAID = [
  ['small', /\b(small|chhoti|choti|chhota|chota|patli|thin)\b|چھوٹ/i],
  ['medium', /\b(medium|darmiyani|darmiyana|normal|regular)\b|درمیان/i],
  ['large', /\b(large|big|bari|badi|bara|bada|moti|thick)\b|بڑ/i],
];
const sizeSaid = (said) => {
  const hits = SIZE_SAID.filter(([, re]) => re.test(String(said || ''))).map(([size]) => size);
  return hits.length === 1 ? hits[0] : null;
};

module.exports = { SIZES, piecesFor, isGenericRoti, whichRotiOptions, pickRoti, sizeSaid };
