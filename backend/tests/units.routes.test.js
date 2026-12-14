// Height/weight units and the custom calorie goal, saved on the account
// (PUT /api/users/setup — Setup, Edit Stats and Profile -> Units all use it).
const request = require('supertest');
const { connect, closeDatabase, clearDatabase } = require('./testDb');
const app = require('../app');
const User = require('../models/User');
const generateToken = require('../utils/generateToken');
const { formatHeight, formatWeight } = require('../utils/units');
const { goalsForUser } = require('../utils/healthMetrics');
const { buildReport } = require('../services/reportService');

beforeAll(async () => connect());
afterEach(async () => clearDatabase());
afterAll(async () => closeDatabase());

const STATS = {
  gender: 'female',
  age: 28,
  height: 168,
  weight: 65,
  activityLevel: 'light',
  goal: 'lose_weight',
  targetWeight: 60,
  isSetupComplete: true,
};

let counter = 0;
const createUser = async (extra = {}) => {
  counter += 1;
  const user = await User.create({ name: 'Units', email: `units${counter}@nutrix.com`, password: 'x', ...STATS, ...extra });
  return { user, token: generateToken(user._id) };
};
const auth = (req, token) => req.set('Authorization', `Bearer ${token}`);

describe('formatting', () => {
  test('height in cm, or feet and inches with cm alongside', () => {
    expect(formatHeight(168, 'cm')).toBe('168 cm');
    expect(formatHeight(168, 'ftin')).toBe('5\' 6" (168 cm)');
    expect(formatHeight(182.9, 'ftin')).toBe('6\' 0" (183 cm)');
    expect(formatHeight(null, 'ftin')).toBe('-');
  });

  test('weight in kg, or pounds with kg alongside', () => {
    expect(formatWeight(65, 'kg')).toBe('65 kg');
    expect(formatWeight(65, 'lb')).toBe('143.3 lb (65 kg)');
    expect(formatWeight(null, 'lb')).toBe('-');
  });
});

describe('units on the account', () => {
  test('a new account starts with cm and kg, and AUTO calorie goal', async () => {
    const { token } = await createUser();
    const res = await auth(request(app).get('/api/users/me'), token);
    expect(res.status).toBe(200);
    expect(res.body.user.heightUnit).toBe('cm');
    expect(res.body.user.weightUnit).toBe('kg');
    expect(res.body.user.customCalorieGoal).toBeNull();
  });

  test('setup saves the units the user picked', async () => {
    const { user, token } = await createUser();
    const res = await auth(request(app).put('/api/users/setup'), token).send({ heightUnit: 'ftin', weightUnit: 'lb' });
    expect(res.status).toBe(200);
    expect(res.body.user.heightUnit).toBe('ftin');
    expect(res.body.user.weightUnit).toBe('lb');
    const saved = await User.findById(user._id);
    expect(saved.heightUnit).toBe('ftin');
    expect(saved.weightUnit).toBe('lb');
    // Stats are untouched by a units-only change.
    expect(saved.height).toBe(168);
    expect(saved.weight).toBe(65);
  });

  test('units can be changed on their own later', async () => {
    const { token } = await createUser({ heightUnit: 'ftin', weightUnit: 'lb' });
    const res = await auth(request(app).put('/api/users/setup'), token).send({ weightUnit: 'kg' });
    expect(res.body.user.heightUnit).toBe('ftin');
    expect(res.body.user.weightUnit).toBe('kg');
  });

  test('rejects an unknown unit', async () => {
    const { token } = await createUser();
    const res = await auth(request(app).put('/api/users/setup'), token).send({ heightUnit: 'm' });
    expect(res.status).toBe(400);
  });
});

describe('custom calorie goal', () => {
  test('Edit Stats saves stats and a custom goal together', async () => {
    const { user, token } = await createUser();
    const res = await auth(request(app).put('/api/users/setup'), token).send({
      height: 170,
      weight: 64,
      targetWeight: 58,
      customCalorieGoal: 1800,
    });
    expect(res.status).toBe(200);
    expect(res.body.user).toMatchObject({ height: 170, weight: 64, targetWeight: 58, customCalorieGoal: 1800 });
    const saved = await User.findById(user._id);
    expect(goalsForUser(saved).calorieGoal).toBe(1800);
    expect(goalsForUser(saved).proteinGoalG).toBe(90); // 1800 * 0.20 / 4
  });

  test('null switches back to AUTO, and leaving it out keeps it', async () => {
    const { user, token } = await createUser({ customCalorieGoal: 1800 });

    await auth(request(app).put('/api/users/setup'), token).send({ weight: 63 });
    expect((await User.findById(user._id)).customCalorieGoal).toBe(1800);

    const res = await auth(request(app).put('/api/users/setup'), token).send({ customCalorieGoal: null });
    expect(res.status).toBe(200);
    expect(res.body.user.customCalorieGoal).toBeNull();
    const saved = await User.findById(user._id);
    expect(goalsForUser(saved).calorieGoal).not.toBe(1800);
  });

  test('rounds to whole kcal and rejects values outside 800-6000', async () => {
    const { token } = await createUser();
    const ok = await auth(request(app).put('/api/users/setup'), token).send({ customCalorieGoal: 1750.6 });
    expect(ok.body.user.customCalorieGoal).toBe(1751);
    const low = await auth(request(app).put('/api/users/setup'), token).send({ customCalorieGoal: 500 });
    expect(low.status).toBe(400);
    const high = await auth(request(app).put('/api/users/setup'), token).send({ customCalorieGoal: 7000 });
    expect(high.status).toBe(400);
  });

  test('Insights use the custom goal', async () => {
    const { token } = await createUser({ customCalorieGoal: 2200 });
    const res = await auth(request(app).get('/api/insights'), token);
    expect(res.status).toBe(200);
    expect(res.body.goals.calorieGoal).toBe(2200);
  });
});

describe('Export Report', () => {
  test('carries the user\'s units and custom goal', async () => {
    const { user } = await createUser({ heightUnit: 'ftin', weightUnit: 'lb', customCalorieGoal: 1900 });
    const report = buildReport({ user, meals: [], period: 'week', today: '2026-12-14' });
    expect(report.profile.heightUnit).toBe('ftin');
    expect(report.profile.weightUnit).toBe('lb');
    expect(report.goals.calorieGoal).toBe(1900);
  });
});
