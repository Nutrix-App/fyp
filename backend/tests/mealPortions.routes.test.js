// The portion question's answers on a meal log (47-class / Part E):
// portionType, suggestedPortion, confirmedPortion — all optional, so meals
// logged before the portion question existed still work.
const request = require('supertest');
const { connect, closeDatabase, clearDatabase } = require('./testDb');
const app = require('../app');
const User = require('../models/User');
const MealLog = require('../models/MealLog');
const generateToken = require('../utils/generateToken');

beforeAll(async () => connect());
afterEach(async () => clearDatabase());
afterAll(async () => closeDatabase());

const createUserAndToken = async () => {
  const user = await User.create({
    name: 'Test User',
    email: 'portions@nutrix.com',
    password: 'irrelevant-for-these-tests',
  });
  return { user, token: generateToken(user._id) };
};

// Nihari: the photo suggested 1 katori (240 g); the user confirmed ½ plate
// (also 240 g, since 1 plate = 2 katori).
const nihariBody = () => ({
  dishName: 'Nihari',
  portionSize: 'medium',
  estimatedGrams: 240,
  calories: 413,
  protein: 30.2,
  carbs: 7.4,
  fats: 29.3,
  confidence: 97,
  foodRatio: 0.3,
  plateDetected: true,
  mealType: 'dinner',
  isManuallyAdjusted: true,
  portionType: 'katori',
  suggestedPortion: { unit: 'katori', amount: 1, grams: 240 },
  confirmedPortion: { unit: 'plate', amount: 0.5, grams: 240 },
});

const postMeal = (token, body) =>
  request(app).post('/api/meals').set('Authorization', `Bearer ${token}`).send(body);

describe('POST /api/meals — portion answers', () => {
  test('saves portionType, suggestedPortion and confirmedPortion and returns them', async () => {
    const { user, token } = await createUserAndToken();

    const res = await postMeal(token, nihariBody());

    expect(res.status).toBe(201);
    expect(res.body.meal).toMatchObject({
      portionType: 'katori',
      suggestedPortion: { unit: 'katori', amount: 1, grams: 240 },
      confirmedPortion: { unit: 'plate', amount: 0.5, grams: 240 },
    });
    // Exactly {unit, amount, grams}: no Mongo _id on the sub-documents.
    expect(Object.keys(res.body.meal.confirmedPortion).sort()).toEqual(['amount', 'grams', 'unit']);

    const saved = await MealLog.findOne({ userId: user._id }).lean();
    expect(saved.portionType).toBe('katori');
    expect(saved.suggestedPortion).toEqual({ unit: 'katori', amount: 1, grams: 240 });
    expect(saved.confirmedPortion).toEqual({ unit: 'plate', amount: 0.5, grams: 240 });
  });

  test('pieces and chamach answers are accepted', async () => {
    const { token } = await createUserAndToken();

    const pieces = await postMeal(token, {
      ...nihariBody(),
      dishName: 'Boiled Egg',
      estimatedGrams: 100,
      calories: 155,
      portionType: 'pieces',
      suggestedPortion: { unit: 'piece', amount: 1, grams: 50 },
      confirmedPortion: { unit: 'piece', amount: 2, grams: 100 },
    });
    const chamach = await postMeal(token, {
      ...nihariBody(),
      dishName: 'Hari Chutney',
      estimatedGrams: 30,
      calories: 12,
      portionType: 'chamach',
      suggestedPortion: { unit: 'chamach', amount: 1, grams: 15 },
      confirmedPortion: { unit: 'chamach', amount: 2, grams: 30 },
    });

    expect(pieces.status).toBe(201);
    expect(pieces.body.meal.confirmedPortion).toEqual({ unit: 'piece', amount: 2, grams: 100 });
    expect(chamach.status).toBe(201);
    expect(chamach.body.meal.confirmedPortion).toEqual({ unit: 'chamach', amount: 2, grams: 30 });
  });

  test('a meal without portion fields (old app / extra item) still logs, with nulls', async () => {
    const { token } = await createUserAndToken();
    const { portionType, suggestedPortion, confirmedPortion, ...oldStyle } = nihariBody();

    const res = await postMeal(token, { ...oldStyle, dishName: 'Mutton Chops' });

    expect(res.status).toBe(201);
    expect(res.body.meal.portionType).toBeNull();
    expect(res.body.meal.suggestedPortion).toBeNull();
    expect(res.body.meal.confirmedPortion).toBeNull();
  });

  test('only the suggestion (no confirmed answer) is fine', async () => {
    const { token } = await createUserAndToken();
    const { confirmedPortion, ...body } = nihariBody();

    const res = await postMeal(token, body);

    expect(res.status).toBe(201);
    expect(res.body.meal.suggestedPortion).toEqual({ unit: 'katori', amount: 1, grams: 240 });
    expect(res.body.meal.confirmedPortion).toBeNull();
  });

  test.each([
    ['an unknown unit', { confirmedPortion: { unit: 'bowl', amount: 1, grams: 240 } }, 'confirmedPortion.unit'],
    ['a zero amount', { confirmedPortion: { unit: 'katori', amount: 0, grams: 0 } }, 'confirmedPortion.amount'],
    ['a negative amount', { suggestedPortion: { unit: 'katori', amount: -1, grams: 240 } }, 'suggestedPortion.amount'],
    ['missing grams', { confirmedPortion: { unit: 'katori', amount: 1 } }, 'confirmedPortion.grams'],
    ['negative grams', { confirmedPortion: { unit: 'katori', amount: 1, grams: -5 } }, 'confirmedPortion.grams'],
    ['a non-object answer', { confirmedPortion: '1 katori' }, 'confirmedPortion'],
    ['an unknown portionType', { portionType: 'plate' }, 'portionType'],
  ])('rejects %s with 400 and saves nothing', async (_label, override, field) => {
    const { user, token } = await createUserAndToken();

    const res = await postMeal(token, { ...nihariBody(), ...override });

    expect(res.status).toBe(400);
    expect(res.body.errors.map((e) => e.path ?? e.param)).toContain(field);
    expect(await MealLog.countDocuments({ userId: user._id })).toBe(0);
  });
});

describe('GET /api/meals — portion answers', () => {
  test('returns the saved answers for new meals and nulls for old ones', async () => {
    const { user, token } = await createUserAndToken();
    await postMeal(token, nihariBody());
    // A meal saved before the portion question existed (no portion fields).
    await MealLog.create({
      userId: user._id,
      dishName: 'Mutton Chops',
      portionSize: 'medium',
      estimatedGrams: 150,
      calories: 413,
      mealType: 'lunch',
    });

    const res = await request(app).get('/api/meals').set('Authorization', `Bearer ${token}`);

    expect(res.status).toBe(200);
    const byDish = Object.fromEntries(res.body.meals.map((m) => [m.dishName, m]));
    expect(byDish.Nihari.confirmedPortion).toEqual({ unit: 'plate', amount: 0.5, grams: 240 });
    expect(byDish['Mutton Chops'].portionType).toBeNull();
    expect(byDish['Mutton Chops'].confirmedPortion).toBeNull();
  });
});
