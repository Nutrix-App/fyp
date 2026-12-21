// Exercise-tab progress saved per user: the 30-day plan and finished
// workouts (/api/exercise).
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

const workout = (overrides = {}) => ({
  workoutId: 'w1',
  planDay: 1,
  title: 'Day 1 - Cardio',
  minutes: 14,
  kcal: 90,
  exerciseCount: 4,
  setsDone: 12,
  seconds: 840,
  complete: true,
  completedAt: '2026-12-16T10:00:00.000Z',
  ...overrides,
});

const emptyPlan = { level: null, startedAt: null, completedDays: [], effort: 0, swaps: [], partial: null };

const get = (token) => auth(request(app).get('/api/exercise/progress'), token);
const putPlan = (token, body) => auth(request(app).put('/api/exercise/monthly-plan'), token).send(body);
const addWorkout = (token, body) => auth(request(app).post('/api/exercise/workouts'), token).send(body);

describe('GET /api/exercise/progress', () => {
  test('401 without a token', async () => {
    const res = await request(app).get('/api/exercise/progress');
    expect(res.status).toBe(401);
  });

  test('a new user gets empty progress (nothing is created)', async () => {
    const { token } = await createUser();
    const res = await get(token);
    expect(res.status).toBe(200);
    expect(res.body).toEqual({ monthlyPlan: emptyPlan, workouts: [] });
    expect(await ExerciseProgress.countDocuments()).toBe(0);
  });
});

describe('PUT /api/exercise/monthly-plan', () => {
  test('saves level, days (deduplicated, sorted), effort and swaps; null level = auto', async () => {
    const { token } = await createUser();
    const swaps = [{ day: 2, from: 'crunches', to: 'dead_bug' }];
    const saved = await putPlan(token, {
      level: 'moderate',
      startedAt: '2026-12-16T00:00:00.000Z',
      completedDays: [3, 1, 3],
      effort: -1,
      swaps,
    });
    expect(saved.status).toBe(200);
    expect(saved.body.monthlyPlan).toEqual({
      level: 'moderate',
      startedAt: '2026-12-16T00:00:00.000Z',
      completedDays: [1, 3],
      effort: -1,
      swaps,
      partial: null,
    });

    const auto = await putPlan(token, { level: null, startedAt: null, completedDays: [] });
    expect(auto.body.monthlyPlan).toEqual(emptyPlan);
  });

  test('rejects a bad level, day, effort or swap', async () => {
    const { token } = await createUser();
    expect((await putPlan(token, { level: 'extreme' })).status).toBe(400);
    expect((await putPlan(token, { completedDays: [32] })).status).toBe(400);
    expect((await putPlan(token, { effort: 3 })).status).toBe(400);
    expect((await putPlan(token, { swaps: [{ day: 1, from: 'bad id!', to: 'x' }] })).status).toBe(400);
  });
});

describe('a half-done plan workout', () => {
  test('is remembered on the account, and cleared with null', async () => {
    const { token } = await createUser();
    const partial = { day: 2, sets: [{ id: 'crunches', done: 3 }, { id: 'dead_bug', done: 1 }] };
    const saved = await putPlan(token, { partial });
    expect(saved.body.monthlyPlan.partial).toEqual(partial);
    expect((await get(token)).body.monthlyPlan.partial).toEqual(partial);
    expect((await putPlan(token, {})).body.monthlyPlan.partial).toBeNull();
    expect((await putPlan(token, { partial: { day: 40, sets: [] } })).status).toBe(400);
    expect((await putPlan(token, { partial: { day: 1, sets: [{ id: 'x y', done: 1 }] } })).status).toBe(400);
  });
});

describe('POST /api/exercise/workouts', () => {
  test('adds to the history; the same workoutId replaces that entry', async () => {
    const { token } = await createUser();
    const first = await addWorkout(token, workout());
    expect(first.status).toBe(201);
    expect(first.body.workouts).toEqual([workout()]);

    const grown = await addWorkout(token, workout({ setsDone: 15, minutes: 17 }));
    expect(grown.body.workouts).toEqual([workout({ setsDone: 15, minutes: 17 })]);
    const res = await addWorkout(token, workout({ workoutId: 'w2', planDay: null, title: 'Practice' }));
    expect(res.body.workouts.map((w) => [w.workoutId, w.planDay])).toEqual([
      ['w1', 1],
      ['w2', null],
    ]);
  });

  test('validates the workout', async () => {
    const { token } = await createUser();
    for (const bad of [{ workoutId: 'a b' }, { minutes: 0 }, { kcal: -1 }, { exerciseCount: -1 }, { setsDone: -1 }, { complete: 'no' }, { title: ' ' }]) {
      expect((await addWorkout(token, workout(bad))).status).toBe(400);
    }
    expect((await request(app).post('/api/exercise/workouts').send(workout())).status).toBe(401);
  });
});

describe('isolation and account deletion', () => {
  test("one user's progress is never seen by another", async () => {
    const a = await createUser();
    const b = await createUser();
    await addWorkout(a.token, workout());
    expect((await get(b.token)).body.workouts).toEqual([]);
  });

  test("DELETE /api/users/me removes only that user's progress", async () => {
    const a = await createUser();
    const b = await createUser();
    await addWorkout(a.token, workout());
    await addWorkout(b.token, workout());
    await auth(request(app).delete('/api/users/me'), a.token);
    expect(await ExerciseProgress.countDocuments()).toBe(1);
    expect((await get(b.token)).body.workouts).toHaveLength(1);
  });
});
