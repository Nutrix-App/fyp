// Categories for Manual Log's "Browse by category" (the 2,488-food list).
//
// final_consolidated_dataset.xlsx has no category column, so a food's category
// is worked out from its names (English dish_name + Roman Urdu name) by the
// word lists below. Nothing is stored: the xlsx and the ManualFood documents
// stay as they are, and changing a list here re-sorts every food.
//
// Order matters: a food goes in the FIRST category whose words it contains
// ("Chicken biryani" -> Rice & Biryani, "Aloo keema" -> Chicken & Meat,
// "Mango lassi" -> Drinks). Foods that match nothing go under Other.

const words = (...list) => new RegExp(`\\b(${list.join('|')})\\b`, 'i');

// A sauce, dressing or dip on its own ("Brown sauce"), not a dish served in
// one ("Baked fish with cheese sauce", "Chocolate sauce steamed cake").
const SAUCE_ONLY = /\b(sauce|dressing|dip|gravy)$/i;
const SERVED_WITH = /\b(with|in)\b/i;

const CATEGORIES = [
  {
    key: 'chutney',
    name: 'Chutney & Sauces',
    test: (n) =>
      words('chutney', 'achaar', 'achar', 'pickle', 'pickled', 'murabba', 'marmalade', 'jam', 'ketchup',
        'mayonnaise', 'salsa', 'pesto', 'hummus', 'guacamole', 'preserves', 'frosting', 'icing', 'tadka', 'baghar', 'powder',
        'garam masala', 'chaat masala', 'kashmiri masala', 'spice', 'spices', 'blend').test(n) ||
      (SAUCE_ONLY.test(n) && !SERVED_WITH.test(n)),
  },
  {
    key: 'drinks',
    name: 'Drinks',
    test: (n) =>
      words('tea', 'chai', 'coffee', 'juice', 'lassi', 'milkshake', 'shake', 'soda', 'water', 'drink',
        'smoothie', 'sharbat', 'sherbet', 'cola', 'lemonade', 'beverage', 'panna', 'thandai', 'kahwa',
        'qehwa', 'latte', 'cappuccino', 'mocktail', 'cooler', 'punch', 'cocoa', 'jal jeera', 'mintade',
        'chaas', 'mattha', 'shikanjabeen', 'shikanjvi', 'falooda', 'gola ganda', 'sprite', 'pepsi', '7up',
        'mountain dew', 'mocha', 'frappe', 'frappuccino').test(n),
  },
  {
    key: 'sweets',
    name: 'Sweets & Desserts',
    test: (n) =>
      words('halwa', 'kheer', 'gulab', 'jamun', 'barfi', 'burfi', 'ladoo', 'laddoo', 'laddu', 'jalebi',
        'cake', 'cakes', 'cookie', 'cookies', 'ice cream', 'kulfi', 'dessert', 'pudding', 'sweet',
        'custard', 'phirni', 'rasmalai', 'chocolate', 'pie', 'brownie', 'candy', 'katli', 'zarda', 'sheer',
        'rabri', 'rasgulla', 'sandesh', 'payasam', 'shrikhand', 'gateau', 'pastry', 'muffin', 'doughnut',
        'donut', 'tart', 'mousse', 'fudge', 'toffee', 'sevaiyan', 'seviyan', 'mithai', 'peda', 'gajak',
        'chikki', 'trifle', 'cheesecake', 'waffle', 'meetha', 'sohan', 'khoya', 'khoa', 'chum chum',
        'chenna', 'chhena', 'gunjia', 'ghujia', 'mal pua', 'malpua', 'shahi tukre', 'pavlova', 'charlotte',
        'butterscotch', 'putharekulu', 'rajbogh', 'naan khatai', 'cupcakes', 'cupcake', 'baklava', 'beignets',
        'cannoli', 'churros', 'creme brulee', 'donuts', 'macarons', 'imarti', 'mutanjan', 'souffle', 'tiramisu',
        'panna cotta', 'eclairs', 'macaroon', 'macaroons', 'waffles').test(n),
  },
  {
    key: 'rice',
    name: 'Rice & Biryani',
    test: (n) => words('rice', 'biryani', 'pulao', 'pulav', 'khichdi', 'khichri', 'pilaf', 'risotto', 'canjee').test(n),
  },
  {
    key: 'breads',
    name: 'Breads',
    test: (n) =>
      words('roti', 'naan', 'paratha', 'parantha', 'chapati', 'chapatti', 'bread', 'bun', 'puri', 'poori',
        'kulcha', 'toast', 'sandwich', 'burger', 'pizza', 'wrap', 'bhatura', 'dosa', 'idli', 'uttapam',
        'appam', 'thepla', 'pancake', 'pancakes', 'tortilla', 'bagel', 'croissant', 'sheermal', 'taftan',
        'phulka', 'missi', 'bagels').test(n),
  },
  {
    key: 'meat',
    name: 'Chicken & Meat',
    test: (n) =>
      words('chicken', 'mutton', 'beef', 'lamb', 'goat', 'keema', 'qeema', 'kebab', 'kabab', 'kebabs', 'tikka',
        'nihari', 'karahi', 'haleem', 'paye', 'meat', 'fish', 'prawn', 'prawns', 'shrimp', 'egg', 'eggs',
        'anda', 'ande', 'anday', 'gosht', 'champ', 'chanp', 'chops', 'turkey', 'tuna', 'salmon', 'sausage',
        'mince', 'qorma', 'korma', 'boti', 'seekh', 'sajji', 'omelette', 'omlet', 'roghan josh', 'steak',
        'filet mignon', 'prime rib', 'duck', 'calamari', 'mussels', 'oysters', 'scallops', 'sushi', 'sashimi',
        'seafood', 'ceviche').test(n),
  },
  {
    key: 'lentils',
    name: 'Lentils & Beans',
    test: (n) =>
      words('dal', 'daal', 'dhal', 'lentil', 'lentils', 'chana', 'channa', 'chickpea', 'chickpeas', 'rajma',
        'beans', 'moong', 'masoor', 'lobia', 'arhar', 'urad', 'mash', 'chole', 'cholay', 'sprouts',
        'dalma', 'pulse', 'sambar', 'rasam', 'tofu', 'tempeh', 'dhansak').test(n),
  },
  {
    key: 'veg',
    name: 'Vegetables & Curries',
    test: (n) =>
      words('aloo', 'gobi', 'gobhi', 'bhindi', 'palak', 'saag', 'sabzi', 'sabji', 'curry', 'potato',
        'potatoes', 'spinach', 'cauliflower', 'okra', 'peas', 'matar', 'mutter', 'vegetable', 'vegetables',
        'tomato', 'tomatoes', 'onion', 'onions', 'carrot', 'carrots', 'cabbage', 'brinjal', 'baingan',
        'karela', 'karele', 'tinda', 'tinde', 'lauki', 'mushroom', 'mushrooms', 'squash', 'broccoli',
        'asparagus', 'celery', 'lettuce', 'cucumber', 'radish', 'mooli', 'beet', 'beets', 'beetroot',
        'pumpkin', 'kaddu', 'gourd', 'zucchini', 'capsicum', 'shimla', 'corn', 'bhutta', 'bharta', 'bhaji',
        'salad', 'coleslaw', 'soup', 'arugula', 'kale', 'collards', 'radicchio', 'fennel', 'turnips',
        'garlic', 'peppers', 'jalapeno', 'bathua', 'methi', 'sarson', 'tori', 'arbi', 'shalgam', 'paneer',
        'jackfruit', 'kathal', 'avial', 'sajina', 'chowder', 'bisque', 'manchurian', 'yam', 'turnip', 'olives').test(n),
  },
  {
    key: 'dairy',
    name: 'Dairy',
    test: (n) => words('milk', 'yogurt', 'yoghurt', 'dahi', 'raita', 'cheese', 'butter', 'cream', 'ghee', 'curd', 'buttermilk', 'doodh').test(n),
  },
  {
    key: 'fruits',
    name: 'Fruits',
    test: (n) =>
      words('apple', 'apples', 'banana', 'bananas', 'mango', 'orange', 'oranges', 'peach', 'peaches',
        'grape', 'grapes', 'guava', 'melon', 'melons', 'watermelon', 'cantaloupe', 'honeydew', 'papaya',
        'pear', 'pears', 'plum', 'apricot', 'berry', 'berries', 'blueberries', 'raspberries', 'strawberry',
        'strawberries', 'pomegranate', 'fruit', 'fruits', 'dates', 'kiwi', 'pineapple', 'cherry', 'cherries',
        'lychee', 'avocado', 'lemon', 'lime', 'fig', 'figs', 'raisins', 'coconut', 'nectarines', 'chikoo',
        'aadoo', 'aam', 'seb', 'kela', 'amrood', 'amarood', 'anaar', 'khajoor', 'angoor', 'ananas', 'plantains').test(n),
  },
  {
    key: 'snacks',
    name: 'Snacks',
    test: (n) =>
      words('samosa', 'pakora', 'pakoda', 'pakode', 'pakore', 'chaat', 'chips', 'fries', 'nuggets', 'roll',
        'rolls', 'biscuit', 'biscuits', 'nimko', 'popcorn', 'nuts', 'almond', 'almonds', 'cashew', 'peanut',
        'peanuts', 'snack', 'cracker', 'crackers', 'mathri', 'dhokla', 'chilla', 'cheela', 'cutlet', 'tikki',
        'vada', 'namkeen', 'puff', 'puffs', 'bhel', 'golgappa', 'oats', 'oatmeal', 'granola', 'cereal',
        'muesli', 'noodles', 'pasta', 'penne', 'macaroni', 'spaghetti', 'upma', 'poha', 'porridge',
        'kachori', 'khakhra', 'papdi', 'sev', 'murmure', 'muthias', 'handvo', 'akhrot', 'badam',
        'hazelnut', 'chilgoza', 'chirgoze', 'namak paray', 'namak paras', 'bhakarwadi', 'dumplings', 'gyoza',
        'lasagna', 'gnocchi', 'ravioli', 'falafel', 'nachos', 'tacos', 'burrito', 'bruschetta', 'edamame', 'ramen', 'pho', 'pad thai', 'noodle',
        'murmura', 'takoyaki', 'poutine', 'hash brown',
        'wheat flakes').test(n),
  },
];

const OTHER = { key: 'other', name: 'Other' };

/// Display order of the grid (the design: Rice & Biryani first, Other last).
const DISPLAY_ORDER = ['rice', 'meat', 'veg', 'lentils', 'breads', 'sweets', 'drinks', 'fruits', 'dairy', 'snacks', 'chutney', 'other'];

const CATEGORY_KEYS = DISPLAY_ORDER;

const nameOf = (key) => (CATEGORIES.find((c) => c.key === key) || OTHER).name;

/// The category key of a food (any object with dishName / urduName).
// "breakfast_burrito" -> "breakfast burrito"; "White sauce (thick)" -> "White sauce".
const clean = (text) => String(text || '').replace(/_/g, ' ').replace(/\s*\([^)]*\)\s*$/, '').trim();

const categoryOf = (food) => {
  const english = clean(food.dishName);
  const names = `${english} ${clean(food.urduName)}`.trim();
  for (const c of CATEGORIES) {
    // The "sauce on its own" check reads the English name's ending.
    if (c.key === 'chutney' ? c.test(names) || c.test(english) : c.test(names)) return c.key;
  }
  return OTHER.key;
};

module.exports = { categoryOf, nameOf, CATEGORY_KEYS, DISPLAY_ORDER };
