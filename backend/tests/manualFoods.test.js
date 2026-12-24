// Part H: the manual-logging food list (final_consolidated_dataset.xlsx ->
// ManualFood), its search, and manual meal logs. The xlsx lives at the repo
// root and is not committed; the import tests skip if it is missing.
const fs = require('fs');
const path = require('path');
const request = require('supertest');
const { connect, closeDatabase } = require('./testDb');
const app = require('../app');
const User = require('../models/User');
const MealLog = require('../models/MealLog');
const ManualFood = require('../models/ManualFood');
const generateToken = require('../utils/generateToken');
const { importManualFoods, DEFAULT_XLSX, EXPECTED_ROWS } = require('../scripts/import_manual_foods');

const CSV = path.resolve(__dirname, '..', '..', 'NutriX_Dish_Data_Final.csv');
const haveXlsx = fs.existsSync(DEFAULT_XLSX);
const withXlsx = haveXlsx ? describe : describe.skip;

let importCounts;
let token;
let user;

beforeAll(async () => {
  await connect();
  if (haveXlsx) importCounts = await importManualFoods(DEFAULT_XLSX, { backupDir: null });
  user = await User.create({ name: 'Manual', email: 'manual@nutrix.com', password: 'irrelevant' });
  token = generateToken(user._id);
}, 120000);
afterEach(async () => MealLog.deleteMany({}));
afterAll(async () => closeDatabase());

const search = (q) =>
  request(app)
    .get('/api/foods/search')
    .query(q === undefined ? {} : { q })
    .set('Authorization', `Bearer ${token}`);

// Minimal CSV reader (quoted fields may hold commas and "" escapes).
const readCsv = (file) => {
  const rows = [];
  let row = [];
  let field = '';
  let quoted = false;
  const text = fs.readFileSync(file, 'utf8').replace(/^﻿/, '');
  for (let i = 0; i < text.length; i += 1) {
    const ch = text[i];
    if (quoted) {
      if (ch === '"' && text[i + 1] === '"') {
        field += '"';
        i += 1;
      } else if (ch === '"') quoted = false;
      else field += ch;
    } else if (ch === '"') quoted = true;
    else if (ch === ',') {
      row.push(field);
      field = '';
    } else if (ch === '\n' || ch === '\r') {
      if (ch === '\r' && text[i + 1] === '\n') i += 1;
      row.push(field);
      rows.push(row);
      row = [];
      field = '';
    } else field += ch;
  }
  if (field || row.length) rows.push([...row, field]);
  const [header, ...body] = rows.filter((r) => r.length > 1);
  return body.map((r) => Object.fromEntries(header.map((h, i) => [h, r[i]])));
};

withXlsx('import of final_consolidated_dataset.xlsx', () => {
  test('imports all 2,488 rows', async () => {
    expect(EXPECTED_ROWS).toBe(2488);
    expect(importCounts.rowsRead).toBe(2488);
    expect(importCounts.inserted).toBe(2488);
    expect(await ManualFood.countDocuments()).toBe(2488);
  });

  test('is safe to run twice: no duplicates, nothing changed', async () => {
    const again = await importManualFoods(DEFAULT_XLSX, { backupDir: null });
    expect(again.inserted).toBe(0);
    expect(again.matched).toBe(2488);
    expect(again.updated).toBe(0);
    expect(await ManualFood.countDocuments()).toBe(2488);
  });

  test('keeps the source columns and the empty-source rows', async () => {
    // 1322 before NutriX_Fixed_Rows_v3; rows 1887 and 2018 now name their source.
    expect(await ManualFood.countDocuments({ matchedDataset: null })).toBe(1305);
    expect(await ManualFood.countDocuments({ nutrixKey: { $ne: null } })).toBe(46);
    expect(await ManualFood.countDocuments({ matchType: 'Proxy' })).toBe(18);
    expect(await ManualFood.countDocuments({ matchType: 'Close' })).toBe(18);
    expect(await ManualFood.countDocuments({ matchType: 'Exact' })).toBe(4);
  });

  // Five rows picked at random (numpy seed 2488) and read with pandas, an
  // independent reader: the imported values must equal them exactly.
  test.each([
    [518, 'Onions, red, raw', 'Laal Pyaaz', 44.0, 9.93, 0.94, 0.1, 'USDA_Raw_Foods_AutoFilled'],
    [
      1736,
      'Garden Harvest Summer Salad',
      'Garden Summer Salad',
      93.96,
      10.0,
      1.98,
      6.07,
      null,
    ],
    [1856, 'Autumn Fig & Green Salad', 'Fresh Green Salad', 123.16, 8.07, 2.2, 9.75, null],
    [1921, 'Steak and Pineapple Rice Bowl', 'Steak Aur Rice Bowl', 173.55, 10.49, 9.37, 10.68, null],
    [2328, 'Scrambled Egg Power Bowl', 'Anda Bhurji Mix', 113.74, 11.52, 5.22, 5.35, null],
  ])('Excel row %i matches the xlsx exactly', async (_row, dishName, urduName, kcal, carbs, protein, fats, source) => {
    const food = await ManualFood.findOne({ dishName }).lean();
    expect(food).toMatchObject({ dishName, urduName, calories: kcal, carbs, protein, fats, matchedDataset: source });
  });

  // Row 2018 had 1.74 kcal; NutriX_Fixed_Rows_v3 replaced it with the Norway food table values.
  test('row 2018 carries the Fixed Rows v3 values', async () => {
    const food = await ManualFood.findOne({ dishName: 'Tropical Tomato Bruschetta' }).lean();
    expect(food).toMatchObject({
      urduName: 'Tamatar Bruschetta (Toast)',
      calories: 111,
      carbs: 15.3,
      protein: 3.3,
      fats: 3.4,
      matchedDataset: 'NutriX_Fixed_Rows_v3 (external source)',
    });
  });

  test('the 46 photo dishes have exactly the CSV values (same as the photo path)', async () => {
    const csv = readCsv(CSV).filter((r) => r.key !== 'other');
    expect(csv).toHaveLength(46);
    for (const row of csv) {
      const food = await ManualFood.findOne({ nutrixKey: row.key }).lean();
      expect(food).not.toBeNull();
      expect([food.calories, food.carbs, food.protein, food.fats]).toEqual([
        Number(row.kcal_100g),
        Number(row.carbs_100g),
        Number(row.protein_100g),
        Number(row.fat_100g),
      ]);
    }
  });
});

withXlsx('GET /api/foods/search', () => {
  test('"Meethi Lassi" finds the sweet lassi by its Roman Urdu name', async () => {
    const res = await search('Meethi Lassi');
    expect(res.status).toBe(200);
    expect(res.body.foods[0]).toMatchObject({
      dishName: 'Sweet Lassi / Meethi Lassi',
      urduName: 'Meethi Lassi',
      calories: 65,
      nutrixKey: null,
    });
  });

  test('"biryani" finds all three biryanis, the photo dish once and first', async () => {
    const res = await search('biryani');
    expect(res.status).toBe(200);
    const names = res.body.foods.map((f) => f.urduName);
    expect(names).toEqual(['Biryani', 'Mutton Biryani', 'Vegetable Biryani']);
    expect(res.body.foods[0].nutrixKey).toBe('biryani');
    expect(res.body.foods.filter((f) => f.nutrixKey === 'biryani')).toHaveLength(1);
  });

  test('a bread carries the grams of one small / medium / large piece', async () => {
    const roti = (await search('roti')).body.foods.find((f) => f.dishName === 'Chapati/Roti');
    expect(roti.pieces).toEqual({ group: 'roti', word: 'roti', small: 27, medium: 40, large: 52 });
    const lassi = (await search('Meethi Lassi')).body.foods[0];
    expect(lassi.pieces).toBeNull();
  });

  test('every bread named in data/breadPieces.json is in the food list', async () => {
    // (The breads added from the roti CSV are checked in their own block below.)
    const { foods, whichRoti, addedFoods } = require('../data/breadPieces.json');
    const added = new Set(addedFoods.map((f) => f.dishName));
    const names = [...Object.keys(foods), ...whichRoti.options.map((o) => o.dishName)].filter((n) => !added.has(n));
    const found = await ManualFood.find({ dishName: { $in: names } }).lean();
    expect(new Set(found.map((f) => f.dishName))).toEqual(new Set(names));
  });

  test('a drink carries the grams of a small / medium / large cup or glass', async () => {
    const lassi = (await search('Meethi Lassi')).body.foods[0];
    expect(lassi.servings).toEqual({ container: 'glass', gramsPerMl: 1.0313, small: 129, medium: 258, large: 387 });
    const roti = (await search('roti')).body.foods.find((f) => f.dishName === 'Chapati/Roti');
    expect(roti.servings).toBeNull();
  });

  test('every drink named in data/drinkServings.json is in the food list', async () => {
    const { foods, generic } = require('../data/drinkServings.json');
    const names = [
      ...Object.keys(foods),
      ...Object.values(generic.defaults),
      ...Object.values(generic.which).flatMap((g) => g.options.map((o) => o.dishName)),
    ];
    const found = await ManualFood.find({ dishName: { $in: names } }).lean();
    expect(new Set(found.map((f) => f.dishName))).toEqual(new Set(names));
  });

  test('ignores case', async () => {
    const lower = await search('meethi lassi');
    const upper = await search('MEETHI LASSI');
    expect(lower.body.foods.map((f) => f.id)).toEqual(upper.body.foods.map((f) => f.id));
    expect(lower.body.foods).toHaveLength(1);
  });

  test('searches the English dish_name too', async () => {
    const res = await search('onions, red');
    expect(res.body.foods.map((f) => f.dishName)).toContain('Onions, red, raw');
  });

  test('an empty query lists the 46 photo dishes', async () => {
    const res = await search('');
    expect(res.status).toBe(200);
    expect(res.body.foods).toHaveLength(46);
    expect(res.body.foods.every((f) => f.nutrixKey)).toBe(true);
  });

  test('regex characters are matched literally, not as a pattern', async () => {
    const res = await search('.*');
    expect(res.status).toBe(200);
    expect(res.body.foods).toHaveLength(0);
  });

  test('returns at most 30 results', async () => {
    const res = await search('a');
    expect(res.body.foods.length).toBe(30);
  });

  test('401 without a token', async () => {
    const res = await request(app).get('/api/foods/search').query({ q: 'biryani' });
    expect(res.status).toBe(401);
  });
});

describe('food categories (worked out from names)', () => {
  const { categoryOf } = require('../utils/foodCategories');
  const cat = (dishName, urduName = dishName) => categoryOf({ dishName, urduName });

  test('puts foods in the first category whose words they contain', () => {
    expect(cat('Chicken biryani')).toBe('rice');
    expect(cat('Aloo Keema')).toBe('meat');
    expect(cat('Mango lassi')).toBe('drinks');
    expect(cat('Sweet peach pickle (Aadoo ka achaar)', 'Aadoo Ka Achaar')).toBe('chutney');
    expect(cat('Naan Khatai')).toBe('sweets');
    expect(cat('Chana Masala')).toBe('lentils');
    expect(cat('Potato cauliflower (Aloo gobhi)', 'Aloo Gobi')).toBe('veg');
    expect(cat('Mango, Tommy Atkins, peeled, raw', 'Aam')).toBe('fruits');
  });

  test('a sauce on its own is a sauce; a dish served in one is not', () => {
    expect(cat('White sauce (thick)')).toBe('chutney');
    expect(cat('Baked fish with cheese sauce')).toBe('meat');
  });

  test('a food that matches nothing is Other', () => {
    expect(cat('Grand Buffet Harvest Platter')).toBe('other');
  });
});

withXlsx('GET /api/foods/categories and search by category', () => {
  const { clearFoodCache } = require('../utils/foodSearch');
  beforeAll(() => clearFoodCache());

  const categories = () => request(app).get('/api/foods/categories').set('Authorization', `Bearer ${token}`);
  const inCategory = (category, q) =>
    request(app)
      .get('/api/foods/search')
      .query(q ? { category, q } : { category })
      .set('Authorization', `Bearer ${token}`);

  test('lists the 12 categories in the grid order; every food is in exactly one', async () => {
    const res = await categories();
    expect(res.status).toBe(200);
    expect(res.body.categories.map((c) => c.key)).toEqual([
      'rice', 'meat', 'veg', 'lentils', 'breads', 'sweets', 'drinks', 'fruits', 'dairy', 'snacks', 'chutney', 'other',
    ]);
    const sum = res.body.categories.reduce((n, c) => n + c.count, 0);
    expect(sum).toBe(EXPECTED_ROWS);
    expect(res.body.total).toBe(EXPECTED_ROWS);
    expect(res.body.photoDishCount).toBe(46);
    const other = res.body.categories.find((c) => c.key === 'other');
    expect(other.count).toBeLessThan(EXPECTED_ROWS * 0.1);
  });

  test('a category lists all its foods, photo dishes first', async () => {
    const counts = (await categories()).body.categories;
    const res = await inCategory('rice');
    expect(res.status).toBe(200);
    expect(res.body.foods).toHaveLength(counts.find((c) => c.key === 'rice').count);
    const firstPlain = res.body.foods.findIndex((f) => !f.nutrixKey);
    expect(res.body.foods.slice(firstPlain).every((f) => !f.nutrixKey)).toBe(true);
    expect(res.body.foods.map((f) => f.urduName)).toEqual(expect.arrayContaining(['Biryani', 'Pulao']));
  });

  test('no photo dish is left in Other', async () => {
    const res = await inCategory('other');
    expect(res.body.foods.filter((f) => f.nutrixKey)).toEqual([]);
  });

  test('q narrows a category', async () => {
    const res = await inCategory('meat', 'tikka');
    expect(res.status).toBe(200);
    expect(res.body.foods.length).toBeGreaterThan(0);
    expect(res.body.foods.every((f) => `${f.dishName} ${f.urduName}`.toLowerCase().includes('tikka'))).toBe(true);
  });

  test('an unknown category is a 400; no token is a 401', async () => {
    expect((await inCategory('pizza')).status).toBe(400);
    expect((await request(app).get('/api/foods/categories')).status).toBe(401);
  });
});

describe('manual meal logs', () => {
  const manualBody = (foodId) => ({
    dishName: 'Sweet Lassi / Meethi Lassi',
    entryMethod: 'manual',
    foodId,
    estimatedGrams: 250,
    calories: 162.5,
    protein: 0,
    carbs: 0,
    fats: 0,
    mealType: 'snack',
  });
  const post = (body) =>
    request(app).post('/api/meals').set('Authorization', `Bearer ${token}`).send(body);

  test('saves the food id, name, grams and values, marked manual (no portionSize needed)', async () => {
    const food = await ManualFood.create({
      dishName: `Test food ${Date.now()}`,
      urduName: 'Test',
      calories: 65,
      carbs: 1,
      protein: 1,
      fats: 1,
    });

    const res = await post(manualBody(String(food._id)));

    expect(res.status).toBe(201);
    expect(res.body.meal).toMatchObject({
      dishName: 'Sweet Lassi / Meethi Lassi',
      entryMethod: 'manual',
      foodId: String(food._id),
      estimatedGrams: 250,
      calories: 162.5,
    });
    expect(res.body.meal.portionSize).toBeUndefined();
    await food.deleteOne();
  });

  test('bread counted by piece keeps its count and size', async () => {
    const res = await post({
      ...manualBody(null),
      dishName: 'Chapati/Roti',
      estimatedGrams: 80,
      portionType: 'pieces',
      confirmedPortion: { unit: 'piece', amount: 2, grams: 80, size: 'medium' },
    });
    expect(res.status).toBe(201);
    expect(res.body.meal.confirmedPortion).toEqual({ unit: 'piece', amount: 2, grams: 80, size: 'medium' });
    const bad = await post({ ...manualBody(null), confirmedPortion: { unit: 'piece', amount: 1, grams: 40, size: 'huge' } });
    expect(bad.status).toBe(400);
  });

  test('a drink by glass keeps its count and size', async () => {
    const res = await post({
      ...manualBody(null),
      dishName: 'Sweet Lassi / Meethi Lassi',
      estimatedGrams: 516,
      portionType: 'drink',
      confirmedPortion: { unit: 'glass', amount: 2, grams: 516, size: 'medium' },
    });
    expect(res.status).toBe(201);
    expect(res.body.meal.portionType).toBe('drink');
    expect(res.body.meal.confirmedPortion).toEqual({ unit: 'glass', amount: 2, grams: 516, size: 'medium' });
  });

  test('a manual barcode food can have no foodId', async () => {
    const res = await post({ ...manualBody(null), dishName: 'Some Biscuits' });
    expect(res.status).toBe(201);
    expect(res.body.meal.foodId).toBeNull();
  });

  test('a manual entry can be 0 kcal (water); a photo meal cannot', async () => {
    const water = await post({ ...manualBody(null), dishName: 'Mineral / Drinking Water', calories: 0 });
    expect(water.status).toBe(201);
    expect(water.body.meal.calories).toBe(0);

    const { entryMethod, foodId, ...body } = manualBody(null);
    const photo = await post({ ...body, entryMethod: 'photo', portionSize: 'medium', calories: 0 });
    expect(photo.status).toBe(400);
    expect(photo.body.errors.map((e) => e.path)).toContain('calories');
  });

  test('a manual photo dish saves its portion answer without a photo suggestion', async () => {
    const res = await post({
      ...manualBody(null),
      dishName: 'Biryani',
      estimatedGrams: 196,
      calories: 323.4,
      portionType: 'katori',
      confirmedPortion: { unit: 'plate', amount: 0.5, grams: 196 },
    });
    expect(res.status).toBe(201);
    expect(res.body.meal).toMatchObject({
      entryMethod: 'manual',
      portionType: 'katori',
      suggestedPortion: null,
      confirmedPortion: { unit: 'plate', amount: 0.5, grams: 196 },
    });
  });

  test('a photo meal still needs portionSize', async () => {
    const { entryMethod, foodId, ...body } = manualBody(null);
    const res = await post({ ...body, entryMethod: 'photo' });
    expect(res.status).toBe(400);
    expect(res.body.errors.map((e) => e.path)).toContain('portionSize');
  });

  test('a bad entryMethod or foodId is rejected', async () => {
    expect((await post({ ...manualBody(null), entryMethod: 'typed' })).status).toBe(400);
    expect((await post(manualBody('not-an-id'))).status).toBe(400);
  });

  test('old meal logs (no entryMethod, no foodId) still load, as photo meals', async () => {
    await MealLog.collection.insertOne({
      userId: user._id,
      dishName: 'Mutton Chops',
      portionSize: 'medium',
      estimatedGrams: 150,
      calories: 413,
      protein: 30,
      carbs: 2,
      fats: 31,
      mealType: 'lunch',
      loggedAt: new Date(),
    });
    await post(manualBody(null));

    const res = await request(app).get('/api/meals').set('Authorization', `Bearer ${token}`);

    expect(res.status).toBe(200);
    const byDish = Object.fromEntries(res.body.meals.map((m) => [m.dishName, m]));
    expect(byDish['Mutton Chops']).toMatchObject({ entryMethod: 'photo', foodId: null, calories: 413 });
    expect(byDish['Sweet Lassi / Meethi Lassi'].entryMethod).toBe('manual');
    expect(res.body.totals.calories).toBe(413 + 162.5);
  });
});

describe('breads added from roti-nutrition-small-medium-large.csv', () => {
  const { importRotiFoods, readRotiCsv } = require('../scripts/import_roti_foods');
  const { clearFoodCache } = require('../utils/foodSearch');
  const bread = require('../data/breadPieces.json');
  let counts;
  beforeAll(async () => {
    counts = await importRotiFoods();
    clearFoodCache();
  });
  afterAll(async () => {
    await ManualFood.deleteMany({ dishName: { $in: bread.addedFoods.map((f) => f.dishName) } });
    if (haveXlsx) await importManualFoods(DEFAULT_XLSX, { backupDir: null });
    clearFoodCache();
  });

  test('adds the 5 breads the xlsx lacks, per-100 g values exactly as in the CSV', async () => {
    expect(counts).toMatchObject({ added: 5, total: 5 });
    const rows = readRotiCsv();
    for (const f of bread.addedFoods) {
      const doc = await ManualFood.findOne({ dishName: f.dishName }).lean();
      const row = rows.find((r) => r.food === f.csvFood && r.size === 'medium');
      expect(doc).toMatchObject({
        calories: Number(row.kcal_per_100g),
        carbs: Number(row.carbs_per_100g),
        protein: Number(row.protein_per_100g),
        fats: Number(row.fat_per_100g),
        matchedDataset: 'roti-nutrition-small-medium-large.csv',
      });
    }
    const again = await importRotiFoods();
    expect(again.added).toBe(0);
  });

  test('8 breads in the xlsx take the CSV per-100 g values; the old ones stay in notes', async () => {
    expect(counts.csvValues).toBe(8);
    const rows = readRotiCsv();
    for (const f of bread.csvValueFoods) {
      const doc = await ManualFood.findOne({ dishName: f.dishName }).lean();
      const row = rows.find((r) => r.food === f.csvFood && r.size === 'medium');
      expect(doc.calories).toBe(Number(row.kcal_per_100g));
      expect(doc.fats).toBe(Number(row.fat_per_100g));
      expect(doc.notes).toMatch(/xlsx values were/);
    }
    const makki = (await search('makki ki roti')).body.foods.find((f) => f.dishName === 'Makki ki roti');
    expect(makki.calories).toBe(224);
    expect((await importRotiFoods()).csvValues).toBe(0); // already set
  });

  test('none of them was already in the xlsx', async () => {
    if (!haveXlsx) return;
    const { readFoods } = require('../scripts/import_manual_foods');
    const xlsx = new Set((await readFoods(DEFAULT_XLSX)).map((f) => f.dishName.toLowerCase()));
    for (const f of bread.addedFoods) expect(xlsx.has(f.dishName.toLowerCase())).toBe(false);
  });

  test('every piece size matches the CSV (small / medium / large grams)', () => {
    const rows = readRotiCsv();
    expect(new Set(rows.map((r) => r.food)).size).toBe(12);
    for (const sized of Object.values(bread.foodSizes)) {
      for (const size of ['small', 'medium', 'large']) {
        const row = rows.find((r) => r.food === sized.csvFood && r.size === size);
        expect(sized.sizes[size]).toBe(Number(row.weight_g));
      }
    }
    // every CSV food is used
    const used = new Set(Object.values(bread.foodSizes).map((s) => s.csvFood));
    for (const r of rows) expect(used.has(r.food)).toBe(true);
  });

  test('every bread and roti button is now in the food list; search finds bajra roti with its sizes', async () => {
    const names = [...Object.keys(bread.foods), ...bread.whichRoti.options.map((o) => o.dishName)];
    const found = await ManualFood.find({ dishName: { $in: names } }).lean();
    expect(new Set(found.map((f) => f.dishName))).toEqual(new Set(names));
    const bajra = (await search('bajra ki roti')).body.foods[0];
    expect(bajra.dishName).toBe('Bajra ki roti');
    expect(bajra.pieces).toEqual({ group: 'roti', word: 'roti', small: 40, medium: 55, large: 70 });
  });
});
