const request = require('supertest');
const mongoose = require('mongoose');
const { connect, closeDatabase, clearDatabase } = require('./testDb');
const app = require('../app');
const User = require('../models/User');
const MealLog = require('../models/MealLog');
const ChatConversation = require('../models/ChatConversation');
const generateToken = require('../utils/generateToken');
const { pktDayRange, todayInPkt } = require('../utils/pktDate');

beforeAll(async () => connect());
afterEach(async () => clearDatabase());
afterAll(async () => closeDatabase());

const createUserAndToken = async (email = 'test@nutrix.com') => {
  const user = await User.create({ name: 'Test User', email, password: 'irrelevant-for-these-tests' });
  return { user, token: generateToken(user._id) };
};

const validMealBody = () => ({
  dishName: 'Chicken Biryani',
  portionSize: 'medium',
  estimatedGrams: 300,
  calories: 495,
  protein: 27,
  carbs: 60,
  fats: 18,
  confidence: 92.4,
  foodRatio: 0.22,
  plateDetected: true,
  mealType: 'lunch',
});

describe('POST /api/meals', () => {
  test('logs a meal and returns the clean response shape', async () => {
    const { token } = await createUserAndToken();

    const res = await request(app)
      .post('/api/meals')
      .set('Authorization', `Bearer ${token}`)
      .send(validMealBody());

    expect(res.status).toBe(201);
    expect(res.body.meal).toMatchObject({
      dishName: 'Chicken Biryani',
      portionSize: 'medium',
      estimatedGrams: 300,
      calories: 495,
      protein: 27,
      carbs: 60,
      fats: 18,
      confidence: 92.4,
      foodRatio: 0.22,
      plateDetected: true,
      mealType: 'lunch',
      isManuallyAdjusted: false,
    });
    expect(res.body.meal.id).toBeDefined();
    expect(res.body.meal._id).toBeUndefined();
    expect(res.body.meal.__v).toBeUndefined();
  });

  test('rejects an invalid portionSize with 400', async () => {
    const { token } = await createUserAndToken();
    const res = await request(app)
      .post('/api/meals')
      .set('Authorization', `Bearer ${token}`)
      .send({ ...validMealBody(), portionSize: 'huge' });
    expect(res.status).toBe(400);
  });

  test('rejects a non-positive calories value with 400', async () => {
    const { token } = await createUserAndToken();
    const res = await request(app)
      .post('/api/meals')
      .set('Authorization', `Bearer ${token}`)
      .send({ ...validMealBody(), calories: 0 });
    expect(res.status).toBe(400);
  });

  test('rejects a non-positive estimatedGrams value with 400', async () => {
    const { token } = await createUserAndToken();
    const res = await request(app)
      .post('/api/meals')
      .set('Authorization', `Bearer ${token}`)
      .send({ ...validMealBody(), estimatedGrams: -5 });
    expect(res.status).toBe(400);
  });

  test('rejects an empty dishName with 400', async () => {
    const { token } = await createUserAndToken();
    const res = await request(app)
      .post('/api/meals')
      .set('Authorization', `Bearer ${token}`)
      .send({ ...validMealBody(), dishName: '' });
    expect(res.status).toBe(400);
  });

  test('rejects a missing mealType with 400', async () => {
    const { token } = await createUserAndToken();
    const body = validMealBody();
    delete body.mealType;
    const res = await request(app).post('/api/meals').set('Authorization', `Bearer ${token}`).send(body);
    expect(res.status).toBe(400);
  });

  test('401s without a token', async () => {
    const res = await request(app).post('/api/meals').send(validMealBody());
    expect(res.status).toBe(401);
  });
});

describe('GET /api/meals', () => {
  test('defaults to today (PKT) and returns correct totals', async () => {
    const { user, token } = await createUserAndToken();
    await MealLog.create({
      userId: user._id,
      dishName: 'A',
      portionSize: 'small',
      estimatedGrams: 100,
      calories: 100,
      protein: 10,
      carbs: 5,
      fats: 2,
      mealType: 'breakfast',
    });
    await MealLog.create({
      userId: user._id,
      dishName: 'B',
      portionSize: 'small',
      estimatedGrams: 100,
      calories: 200,
      protein: 20,
      carbs: 10,
      fats: 4,
      mealType: 'lunch',
    });

    const res = await request(app).get('/api/meals').set('Authorization', `Bearer ${token}`);

    expect(res.status).toBe(200);
    expect(res.body.meals).toHaveLength(2);
    expect(res.body.totals).toEqual({ calories: 300, protein: 30, carbs: 15, fats: 6 });
  });

  test('only returns the requesting user\'s meals', async () => {
    const { user: userA, token: tokenA } = await createUserAndToken('a@nutrix.com');
    const { user: userB } = await createUserAndToken('b@nutrix.com');
    await MealLog.create({
      userId: userA._id,
      dishName: 'Mine',
      portionSize: 'small',
      estimatedGrams: 100,
      calories: 100,
      mealType: 'snack',
    });
    await MealLog.create({
      userId: userB._id,
      dishName: 'NotMine',
      portionSize: 'small',
      estimatedGrams: 100,
      calories: 999,
      mealType: 'snack',
    });

    const res = await request(app).get('/api/meals').set('Authorization', `Bearer ${tokenA}`);

    expect(res.body.meals).toHaveLength(1);
    expect(res.body.meals[0].dishName).toBe('Mine');
  });

  test('filters by an explicit ?date=YYYY-MM-DD', async () => {
    const { user, token } = await createUserAndToken();
    const { start: todayStart } = pktDayRange(todayInPkt());
    const yesterday = new Date(todayStart.getTime() - 24 * 60 * 60 * 1000 + 60 * 60 * 1000); // yesterday, 1am PKT

    await MealLog.create({
      userId: user._id,
      dishName: 'Yesterday meal',
      portionSize: 'small',
      estimatedGrams: 100,
      calories: 100,
      mealType: 'snack',
      loggedAt: yesterday,
    });

    const todayRes = await request(app).get('/api/meals').set('Authorization', `Bearer ${token}`);
    expect(todayRes.body.meals).toHaveLength(0);

    const yesterdayDateStr = yesterday.toISOString().slice(0, 10);
    // yesterday 1am PKT is UTC-5hrs = still "yesterday" UTC-date-wise too
    // in most cases, but query by the PKT date string directly to avoid
    // relying on that.
    const pktDateStr = new Date(yesterday.getTime() + 5 * 60 * 60 * 1000).toISOString().slice(0, 10);
    const yesterdayRes = await request(app)
      .get(`/api/meals?date=${pktDateStr}`)
      .set('Authorization', `Bearer ${token}`);
    expect(yesterdayRes.body.meals).toHaveLength(1);
    expect(yesterdayRes.body.meals[0].dishName).toBe('Yesterday meal');
    void yesterdayDateStr; // (kept for clarity of intent, unused directly)
  });

  test('a meal logged just before PKT midnight lands on the earlier PKT day', async () => {
    const { user, token } = await createUserAndToken();
    // 2026-08-19T18:59:59Z = 2026-08-19T23:59:59+05:00 (PKT) — one second
    // before PKT midnight, so this belongs to the PKT day "2026-08-19",
    // even though in UTC it's already past 18:00 (which is NOT yet a new
    // UTC day either, chosen deliberately to isolate the PKT-vs-UTC
    // distinction from an unrelated UTC-day-rollover).
    const justBeforePktMidnight = new Date('2026-08-19T18:59:59.000Z');
    await MealLog.create({
      userId: user._id,
      dishName: 'Late night snack',
      portionSize: 'small',
      estimatedGrams: 50,
      calories: 80,
      mealType: 'snack',
      loggedAt: justBeforePktMidnight,
    });

    const sameDay = await request(app)
      .get('/api/meals?date=2026-08-19')
      .set('Authorization', `Bearer ${token}`);
    expect(sameDay.body.meals).toHaveLength(1);

    const nextDay = await request(app)
      .get('/api/meals?date=2026-08-20')
      .set('Authorization', `Bearer ${token}`);
    expect(nextDay.body.meals).toHaveLength(0);
  });

  test('a meal logged just after PKT midnight lands on the later PKT day', async () => {
    const { user, token } = await createUserAndToken();
    // 2026-08-19T19:00:01Z = 2026-08-20T00:00:01+05:00 (PKT) — one second
    // after PKT midnight.
    const justAfterPktMidnight = new Date('2026-08-19T19:00:01.000Z');
    await MealLog.create({
      userId: user._id,
      dishName: 'Just past midnight',
      portionSize: 'small',
      estimatedGrams: 50,
      calories: 80,
      mealType: 'snack',
      loggedAt: justAfterPktMidnight,
    });

    const prevDay = await request(app)
      .get('/api/meals?date=2026-08-19')
      .set('Authorization', `Bearer ${token}`);
    expect(prevDay.body.meals).toHaveLength(0);

    const sameDay = await request(app)
      .get('/api/meals?date=2026-08-20')
      .set('Authorization', `Bearer ${token}`);
    expect(sameDay.body.meals).toHaveLength(1);
  });

  test('400s on a malformed date', async () => {
    const { token } = await createUserAndToken();
    const res = await request(app).get('/api/meals?date=20-08-2026').set('Authorization', `Bearer ${token}`);
    expect(res.status).toBe(400);
  });

  test('401s without a token', async () => {
    const res = await request(app).get('/api/meals');
    expect(res.status).toBe(401);
  });
});

describe('GET /api/meals/history', () => {
  test('defaults to the last 7 PKT days, oldest first', async () => {
    const { user, token } = await createUserAndToken();
    const { start: todayStart } = pktDayRange(todayInPkt());

    await MealLog.create({
      userId: user._id,
      dishName: 'Today',
      portionSize: 'small',
      estimatedGrams: 100,
      calories: 100,
      mealType: 'lunch',
      loggedAt: new Date(todayStart.getTime() + 60 * 60 * 1000),
    });
    await MealLog.create({
      userId: user._id,
      dishName: '6 days ago',
      portionSize: 'small',
      estimatedGrams: 100,
      calories: 150,
      mealType: 'breakfast',
      loggedAt: new Date(todayStart.getTime() - 6 * 24 * 60 * 60 * 1000 + 60 * 60 * 1000),
    });
    await MealLog.create({
      userId: user._id,
      dishName: '8 days ago — out of range',
      portionSize: 'small',
      estimatedGrams: 100,
      calories: 999,
      mealType: 'breakfast',
      loggedAt: new Date(todayStart.getTime() - 8 * 24 * 60 * 60 * 1000 + 60 * 60 * 1000),
    });

    const res = await request(app).get('/api/meals/history').set('Authorization', `Bearer ${token}`);

    expect(res.status).toBe(200);
    expect(res.body.meals).toHaveLength(2);
    expect(res.body.meals[0].dishName).toBe('6 days ago');
    expect(res.body.meals[1].dishName).toBe('Today');
  });

  test('respects an explicit ?days= window', async () => {
    const { user, token } = await createUserAndToken();
    const { start: todayStart } = pktDayRange(todayInPkt());
    await MealLog.create({
      userId: user._id,
      dishName: '3 days ago',
      portionSize: 'small',
      estimatedGrams: 100,
      calories: 100,
      mealType: 'lunch',
      loggedAt: new Date(todayStart.getTime() - 3 * 24 * 60 * 60 * 1000 + 60 * 60 * 1000),
    });

    const shortRes = await request(app)
      .get('/api/meals/history?days=2')
      .set('Authorization', `Bearer ${token}`);
    expect(shortRes.body.meals).toHaveLength(0);

    const longRes = await request(app)
      .get('/api/meals/history?days=4')
      .set('Authorization', `Bearer ${token}`);
    expect(longRes.body.meals).toHaveLength(1);
  });

  test('only returns the requesting user\'s meals', async () => {
    const { user: userA, token: tokenA } = await createUserAndToken('a@nutrix.com');
    const { user: userB } = await createUserAndToken('b@nutrix.com');
    await MealLog.create({
      userId: userA._id,
      dishName: 'Mine',
      portionSize: 'small',
      estimatedGrams: 100,
      calories: 100,
      mealType: 'snack',
    });
    await MealLog.create({
      userId: userB._id,
      dishName: 'NotMine',
      portionSize: 'small',
      estimatedGrams: 100,
      calories: 999,
      mealType: 'snack',
    });

    const res = await request(app).get('/api/meals/history').set('Authorization', `Bearer ${tokenA}`);
    expect(res.body.meals).toHaveLength(1);
    expect(res.body.meals[0].dishName).toBe('Mine');
  });

  test('400s on an out-of-range ?days=', async () => {
    const { token } = await createUserAndToken();
    const res = await request(app)
      .get('/api/meals/history?days=99')
      .set('Authorization', `Bearer ${token}`);
    expect(res.status).toBe(400);
  });

  test('401s without a token', async () => {
    const res = await request(app).get('/api/meals/history');
    expect(res.status).toBe(401);
  });
});

describe('DELETE /api/meals/:id', () => {
  test('deletes the meal and it no longer appears in GET', async () => {
    const { user, token } = await createUserAndToken();
    const meal = await MealLog.create({
      userId: user._id,
      dishName: 'To delete',
      portionSize: 'small',
      estimatedGrams: 100,
      calories: 100,
      mealType: 'snack',
    });

    const deleteRes = await request(app)
      .delete(`/api/meals/${meal._id}`)
      .set('Authorization', `Bearer ${token}`);
    expect(deleteRes.status).toBe(200);

    const getRes = await request(app).get('/api/meals').set('Authorization', `Bearer ${token}`);
    expect(getRes.body.meals).toHaveLength(0);
  });

  test('404s (not 403) when the meal belongs to someone else', async () => {
    const { user: owner } = await createUserAndToken('owner@nutrix.com');
    const { token: otherToken } = await createUserAndToken('other@nutrix.com');
    const meal = await MealLog.create({
      userId: owner._id,
      dishName: 'Not yours',
      portionSize: 'small',
      estimatedGrams: 100,
      calories: 100,
      mealType: 'snack',
    });

    const res = await request(app)
      .delete(`/api/meals/${meal._id}`)
      .set('Authorization', `Bearer ${otherToken}`);
    expect(res.status).toBe(404);

    const stillThere = await MealLog.findById(meal._id);
    expect(stillThere).not.toBeNull();
  });

  test('404s for a nonexistent (but validly-formatted) id', async () => {
    const { token } = await createUserAndToken();
    const fakeId = new mongoose.Types.ObjectId();
    const res = await request(app).delete(`/api/meals/${fakeId}`).set('Authorization', `Bearer ${token}`);
    expect(res.status).toBe(404);
  });

  test('404s (not 500) for a malformed id', async () => {
    const { token } = await createUserAndToken();
    const res = await request(app)
      .delete('/api/meals/not-a-real-id')
      .set('Authorization', `Bearer ${token}`);
    expect(res.status).toBe(404);
  });

  test('401s without a token', async () => {
    const fakeId = new mongoose.Types.ObjectId();
    const res = await request(app).delete(`/api/meals/${fakeId}`);
    expect(res.status).toBe(401);
  });
});

describe('PATCH /api/meals/:id', () => {
  test('updates the given fields and sets isManuallyAdjusted true', async () => {
    const { user, token } = await createUserAndToken();
    const meal = await MealLog.create({
      userId: user._id,
      dishName: 'Aloo Gobi',
      portionSize: 'small',
      estimatedGrams: 100,
      calories: 125,
      mealType: 'breakfast',
    });

    const res = await request(app)
      .patch(`/api/meals/${meal._id}`)
      .set('Authorization', `Bearer ${token}`)
      .send({ dishName: 'Aloo Mutter', calories: 110, protein: 4, carbs: 13, fats: 5 });

    expect(res.status).toBe(200);
    expect(res.body.meal).toMatchObject({
      dishName: 'Aloo Mutter',
      calories: 110,
      protein: 4,
      carbs: 13,
      fats: 5,
      isManuallyAdjusted: true,
    });
    // Untouched fields stay as they were.
    expect(res.body.meal.portionSize).toBe('small');
    expect(res.body.meal.estimatedGrams).toBe(100);
  });

  test('404s (not 403) when the meal belongs to someone else', async () => {
    const { user: owner } = await createUserAndToken('owner2@nutrix.com');
    const { token: otherToken } = await createUserAndToken('other2@nutrix.com');
    const meal = await MealLog.create({
      userId: owner._id,
      dishName: 'Not yours',
      portionSize: 'small',
      estimatedGrams: 100,
      calories: 100,
      mealType: 'snack',
    });

    const res = await request(app)
      .patch(`/api/meals/${meal._id}`)
      .set('Authorization', `Bearer ${otherToken}`)
      .send({ calories: 999 });
    expect(res.status).toBe(404);

    const untouched = await MealLog.findById(meal._id);
    expect(untouched.calories).toBe(100);
    expect(untouched.isManuallyAdjusted).toBe(false);
  });

  test('404s for a nonexistent id', async () => {
    const { token } = await createUserAndToken();
    const fakeId = new mongoose.Types.ObjectId();
    const res = await request(app)
      .patch(`/api/meals/${fakeId}`)
      .set('Authorization', `Bearer ${token}`)
      .send({ calories: 100 });
    expect(res.status).toBe(404);
  });

  test('401s without a token', async () => {
    const fakeId = new mongoose.Types.ObjectId();
    const res = await request(app).patch(`/api/meals/${fakeId}`).send({ calories: 100 });
    expect(res.status).toBe(401);
  });
});

describe('account-deletion cascade regression (DELETE /api/users/me)', () => {
  test('removes all of the deleted user\'s meal logs', async () => {
    const { user, token } = await createUserAndToken();
    await MealLog.create({
      userId: user._id,
      dishName: 'Should be deleted',
      portionSize: 'small',
      estimatedGrams: 100,
      calories: 100,
      mealType: 'snack',
    });
    const { user: otherUser } = await createUserAndToken('untouched@nutrix.com');
    await MealLog.create({
      userId: otherUser._id,
      dishName: 'Should survive',
      portionSize: 'small',
      estimatedGrams: 100,
      calories: 100,
      mealType: 'snack',
    });

    const res = await request(app).delete('/api/users/me').set('Authorization', `Bearer ${token}`);
    expect(res.status).toBe(200);

    const remainingForDeletedUser = await MealLog.countDocuments({ userId: user._id });
    expect(remainingForDeletedUser).toBe(0);

    const remainingForOtherUser = await MealLog.countDocuments({ userId: otherUser._id });
    expect(remainingForOtherUser).toBe(1);
  });

  test('removes all of the deleted user\'s NutriBot chat conversations', async () => {
    const { user, token } = await createUserAndToken();
    await ChatConversation.create({
      userId: user._id,
      title: 'Should be deleted',
      messages: [{ sender: 'user', text: 'hi' }],
    });
    const { user: otherUser } = await createUserAndToken('untouched-chat@nutrix.com');
    await ChatConversation.create({
      userId: otherUser._id,
      title: 'Should survive',
      messages: [{ sender: 'user', text: 'hi' }],
    });

    const res = await request(app).delete('/api/users/me').set('Authorization', `Bearer ${token}`);
    expect(res.status).toBe(200);

    expect(await ChatConversation.countDocuments({ userId: user._id })).toBe(0);
    expect(await ChatConversation.countDocuments({ userId: otherUser._id })).toBe(1);
  });
});
