// Exercise-tab progress saved per user: challenges, custom plans and the
// 30-day monthly plan (/api/exercise).
const request = require('supertest');
const { connect, closeDatabase, clearDatabase } = require('./testDb');
const app = require('../app');
const User = require('../models/User');
const ExerciseProgress = require('../models/ExerciseProgress');
const generateToken = require('../utils/generateToken');

beforeAll(async () => connect());
afterEach(async () => clearDatabase());
afterAll(async () => closeDatabase());

let counter = 0;
const createUser = async () => {
  counter += 1;
  const user = await User.create({
    name: 'Exercise',
    email: `exercise${counter}@nutrix.com`,
    password: 'irrelevant',
  });
  return { user, token: generateToken(user._id) };
};

const auth = (req, token) => req.set('Authorization', `Bearer ${token}`);

const plan = (overrides = {}) => ({
  planId: '1734000000000',
  title: '20 min Beginner · Abs',
  bodyParts: ['abs'],
  level: 'beginner',
  durationMinutes: 20,
  exerciseIds: ['crunches', 'plank'],
  createdAt: '2026-12-13T10:00:00.000Z',
  ...overrides,
});

describe('GET /api/exercise/progress', () => {
  test('401 without a token', async () => {
    const res = await request(app).get('/api/exercise/progress');
    expect(res.status).toBe(401);
  });

  test('a new user gets empty progress (nothing is created)', async () => {
    const { token } = await createUser();
    const res = await auth(request(app).get('/api/exercise/progress'), token);
    expect(res.status).toBe(200);
    expect(res.body).toEqual({
      challenges: [],
      customPlans: [],
      monthlyPlan: { level: null, startedAt: null, completedDays: [] },
    });
    expect(await ExerciseProgress.countDocuments()).toBe(0);
  });
});

describe('challenges', () => {
  test('start, then complete days; repeating keeps one entry and no duplicate days', async () => {
    const { token } = await createUser();
    const start = await auth(request(app).post('/api/exercise/challenges/core_crusher/start'), token);
    expect(start.status).toBe(200);
    expect(start.body.challenges).toHaveLength(1);
    expect(start.body.challenges[0].challengeId).toBe('core_crusher');
    const startedAt = start.body.challenges[0].startedAt;

    await auth(request(app).post('/api/exercise/challenges/core_crusher/start'), token);
    await auth(request(app).post('/api/exercise/challenges/core_crusher/days/2'), token);
    await auth(request(app).post('/api/exercise/challenges/core_crusher/days/1'), token);
    const res = await auth(request(app).post('/api/exercise/challenges/core_crusher/days/2'), token);

    expect(res.body.challenges).toEqual([{ challengeId: 'core_crusher', startedAt, completedDays: [1, 2] }]);
  });

  test('completing a day of a not-started challenge starts it', async () => {
    const { token } = await createUser();
    const res = await auth(request(app).post('/api/exercise/challenges/full_body_blast/days/1'), token);
    expect(res.status).toBe(200);
    expect(res.body.challenges[0]).toMatchObject({ challengeId: 'full_body_blast', completedDays: [1] });
  });

  test('rejects a bad day or id', async () => {
    const { token } = await createUser();
    const zero = await auth(request(app).post('/api/exercise/challenges/core_crusher/days/0'), token);
    expect(zero.status).toBe(400);
    const big = await auth(request(app).post('/api/exercise/challenges/core_crusher/days/61'), token);
    expect(big.status).toBe(400);
    const badId = await auth(request(app).post('/api/exercise/challenges/bad%20id!/start'), token);
    expect(badId.status).toBe(400);
  });
});

describe('custom plans', () => {
  test('save, list, replace by planId, delete', async () => {
    const { token } = await createUser();
    const saved = await auth(request(app).post('/api/exercise/custom-plans'), token).send(plan());
    expect(saved.status).toBe(201);
    expect(saved.body.customPlans).toEqual([plan()]);

    const replaced = await auth(request(app).post('/api/exercise/custom-plans'), token).send(
      plan({ title: 'Renamed', exerciseIds: ['plank'] })
    );
    expect(replaced.body.customPlans).toHaveLength(1);
    expect(replaced.body.customPlans[0]).toMatchObject({ title: 'Renamed', exerciseIds: ['plank'] });

    const got = await auth(request(app).get('/api/exercise/progress'), token);
    expect(got.body.customPlans[0].title).toBe('Renamed');

    const deleted = await auth(request(app).delete('/api/exercise/custom-plans/1734000000000'), token);
    expect(deleted.status).toBe(200);
    expect(deleted.body.customPlans).toEqual([]);
  });

  test('deleting an unknown plan is 404', async () => {
    const { token } = await createUser();
    const res = await auth(request(app).delete('/api/exercise/custom-plans/nope'), token);
    expect(res.status).toBe(404);
  });

  test('validates the plan', async () => {
    const { token } = await createUser();
    const badLevel = await auth(request(app).post('/api/exercise/custom-plans'), token).send(plan({ level: 'expert' }));
    expect(badLevel.status).toBe(400);
    const noExercises = await auth(request(app).post('/api/exercise/custom-plans'), token).send(
      plan({ exerciseIds: [] })
    );
    expect(noExercises.status).toBe(400);
    const noTitle = await auth(request(app).post('/api/exercise/custom-plans'), token).send(plan({ title: '' }));
    expect(noTitle.status).toBe(400);
  });
});

describe('PUT /api/exercise/monthly-plan', () => {
  test('saves level, start date and days (deduplicated, sorted); null level = auto', async () => {
    const { token } = await createUser();
    const res = await auth(request(app).put('/api/exercise/monthly-plan'), token).send({
      level: 'moderate',
      startedAt: '2026-12-01T05:00:00.000Z',
      completedDays: [3, 1, 3],
    });
    expect(res.status).toBe(200);
    expect(res.body.monthlyPlan).toEqual({
      level: 'moderate',
      startedAt: '2026-12-01T05:00:00.000Z',
      completedDays: [1, 3],
    });

    const reset = await auth(request(app).put('/api/exercise/monthly-plan'), token).send({
      level: null,
      startedAt: null,
      completedDays: [],
    });
    expect(reset.body.monthlyPlan).toEqual({ level: null, startedAt: null, completedDays: [] });
  });

  test('rejects a bad level or day', async () => {
    const { token } = await createUser();
    const badLevel = await auth(request(app).put('/api/exercise/monthly-plan'), token).send({ level: 'extreme' });
    expect(badLevel.status).toBe(400);
    const badDay = await auth(request(app).put('/api/exercise/monthly-plan'), token).send({ completedDays: [32] });
    expect(badDay.status).toBe(400);
  });
});

describe('isolation and account deletion', () => {
  test("one user's progress is never seen by another", async () => {
    const a = await createUser();
    const b = await createUser();
    await auth(request(app).post('/api/exercise/challenges/core_crusher/days/1'), a.token);
    await auth(request(app).post('/api/exercise/custom-plans'), a.token).send(plan());

    const res = await auth(request(app).get('/api/exercise/progress'), b.token);
    expect(res.body.challenges).toEqual([]);
    expect(res.body.customPlans).toEqual([]);
    // b cannot delete a's plan either
    const del = await auth(request(app).delete('/api/exercise/custom-plans/1734000000000'), b.token);
    expect(del.status).toBe(404);
  });

  test('DELETE /api/users/me removes only that user\'s progress', async () => {
    const a = await createUser();
    const b = await createUser();
    await auth(request(app).post('/api/exercise/challenges/core_crusher/days/1'), a.token);
    await auth(request(app).post('/api/exercise/challenges/core_crusher/days/1'), b.token);

    const res = await auth(request(app).delete('/api/users/me'), a.token);
    expect(res.status).toBe(200);
    expect(await ExerciseProgress.countDocuments({ userId: a.user._id })).toBe(0);
    expect(await ExerciseProgress.countDocuments({ userId: b.user._id })).toBe(1);
  });
});
