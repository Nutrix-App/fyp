const request = require('supertest');
const { connect, closeDatabase, clearDatabase } = require('./testDb');
const app = require('../app');
const User = require('../models/User');
const MealLog = require('../models/MealLog');
const generateToken = require('../utils/generateToken');
const { goalsForUser } = require('../utils/healthMetrics');

beforeAll(async () => connect());
afterEach(async () => clearDatabase());
afterAll(async () => closeDatabase());

// A profile with every stat the calorie-goal formula needs.
const completeSetup = {
  gender: 'male',
  age: 25,
  height: 175,
  weight: 70,
  activityLevel: 'light',
  goal: 'maintain_weight',
  targetWeight: 70,
  isSetupComplete: true,
};

const createUser = async (email = 'insights@nutrix.com', extra = completeSetup) => {
  const user = await User.create({ name: 'Test User', email, password: 'irrelevant', ...extra });
  return { user, token: generateToken(user._id) };
};

const logMeal = (userId, over = {}) =>
  MealLog.create({
    userId,
    dishName: 'Test Dish',
    portionSize: 'medium',
    estimatedGrams: 250,
    calories: 500,
    protein: 20,
    carbs: 60,
    fats: 15,
    mealType: 'lunch',
    loggedAt: new Date(),
    ...over,
  });

describe('GET /api/insights', () => {
  test('401 without a token', async () => {
    const res = await request(app).get('/api/insights');
    expect(res.status).toBe(401);
  });

  test('response has insights / goals / todayTotals / generatedAt', async () => {
    const { token } = await createUser();
    const res = await request(app).get('/api/insights').set('Authorization', `Bearer ${token}`);

    expect(res.status).toBe(200);
    expect(Array.isArray(res.body.insights)).toBe(true);
    expect(res.body.goals).toMatchObject(goalsForUser(completeSetup));
    expect(res.body.todayTotals).toEqual({ calories: 0, protein: 0, carbs: 0, fats: 0 });
    expect(typeof res.body.generatedAt).toBe('string');
  });

  test('complete profile with no meals -> no-data prompt, goals still present', async () => {
    const { token } = await createUser();
    const res = await request(app).get('/api/insights').set('Authorization', `Bearer ${token}`);

    expect(res.body.goals).not.toBeNull();
    expect(res.body.insights.map((c) => c.id)).toEqual(['no-data']);
  });

  test('incomplete profile -> goals null and a single setup-incomplete card', async () => {
    const { token } = await createUser('nostats@nutrix.com', { goal: 'lose_weight' }); // no height/weight/age
    const res = await request(app).get('/api/insights').set('Authorization', `Bearer ${token}`);

    expect(res.body.goals).toBeNull();
    expect(res.body.insights).toHaveLength(1);
    expect(res.body.insights[0].id).toBe('setup-incomplete');
  });

  test('a low-protein day surfaces the protein-low suggestion and real todayTotals', async () => {
    const { user, token } = await createUser();
    await logMeal(user._id, { calories: 800, protein: 25, carbs: 110, fats: 20 });

    const res = await request(app).get('/api/insights').set('Authorization', `Bearer ${token}`);

    expect(res.body.todayTotals).toMatchObject({ calories: 800, protein: 25 });
    expect(res.body.insights.map((c) => c.id)).toContain('protein-low');
  });

  test('a high-calorie day surfaces the calories-over warning', async () => {
    const { user, token } = await createUser();
    await logMeal(user._id, { calories: 3200, protein: 130, carbs: 300, fats: 120 });

    const res = await request(app).get('/api/insights').set('Authorization', `Bearer ${token}`);
    expect(res.body.insights.map((c) => c.id)).toContain('calories-over');
  });

  test("only the caller's own meals are counted", async () => {
    const { token } = await createUser('a@nutrix.com');
    const { user: other } = await createUser('b@nutrix.com');
    await logMeal(other._id, { calories: 3000, protein: 10 });

    const res = await request(app).get('/api/insights').set('Authorization', `Bearer ${token}`);

    expect(res.body.todayTotals).toEqual({ calories: 0, protein: 0, carbs: 0, fats: 0 });
    expect(res.body.insights.map((c) => c.id)).toEqual(['no-data']);
  });
});
