// Meal reminders saved per user (/api/reminders).
const request = require('supertest');
const { connect, closeDatabase, clearDatabase } = require('./testDb');
const app = require('../app');
const User = require('../models/User');
const ReminderList = require('../models/ReminderList');
const generateToken = require('../utils/generateToken');

beforeAll(async () => connect());
afterEach(async () => clearDatabase());
afterAll(async () => closeDatabase());

let counter = 0;
const createUser = async () => {
  counter += 1;
  const user = await User.create({ name: 'Rem', email: `rem${counter}@nutrix.com`, password: 'irrelevant' });
  return { user, token: generateToken(user._id) };
};
const auth = (req, token) => req.set('Authorization', `Bearer ${token}`);
const list = (token) => auth(request(app).get('/api/reminders'), token);

describe('GET /api/reminders', () => {
  test('401 without a token', async () => {
    expect((await request(app).get('/api/reminders')).status).toBe(401);
  });

  test('a new user gets the 5 default reminders, all OFF, sorted by time', async () => {
    const { token } = await createUser();
    const res = await list(token);
    expect(res.status).toBe(200);
    expect(res.body.reminders.map(({ mealType, hour, minute, enabled }) => [mealType, hour, minute, enabled])).toEqual([
      ['breakfast', 8, 30, false],
      ['lunch', 13, 0, false],
      ['snack', 16, 0, false],
      ['workout', 18, 0, false],
      ['dinner', 19, 30, false],
    ]);
    expect(res.body.reminders.every((r) => typeof r.id === 'string')).toBe(true);
  });

  test('fetching again does not add the defaults twice', async () => {
    const { token } = await createUser();
    await list(token);
    const res = await list(token);
    expect(res.body.reminders).toHaveLength(5);
    expect(await ReminderList.countDocuments()).toBe(1);
  });
});

describe('changing reminders', () => {
  test('add (on by default), turn on/off, change time, delete', async () => {
    const { token } = await createUser();
    const added = await auth(request(app).post('/api/reminders'), token).send({
      mealType: 'breakfast',
      hour: 7,
      minute: 15,
    });
    expect(added.status).toBe(201);
    expect(added.body.reminders).toHaveLength(6);
    const created = added.body.reminders.find((r) => r.id === added.body.createdId);
    expect(created).toMatchObject({ mealType: 'breakfast', hour: 7, minute: 15, enabled: true });
    expect(added.body.reminders[0].id).toBe(created.id); // 07:15 sorts first

    const off = await auth(request(app).patch(`/api/reminders/${created.id}`), token).send({ enabled: false });
    expect(off.body.reminders.find((r) => r.id === created.id).enabled).toBe(false);

    const moved = await auth(request(app).patch(`/api/reminders/${created.id}`), token).send({ hour: 21, minute: 5 });
    expect(moved.body.reminders.find((r) => r.id === created.id)).toMatchObject({ hour: 21, minute: 5 });

    const deleted = await auth(request(app).delete(`/api/reminders/${created.id}`), token);
    expect(deleted.status).toBe(200);
    expect(deleted.body.reminders.some((r) => r.id === created.id)).toBe(false);
  });

  test('deleting all reminders keeps the list empty (defaults do not come back)', async () => {
    const { token } = await createUser();
    const { body } = await list(token);
    for (const r of body.reminders) {
      await auth(request(app).delete(`/api/reminders/${r.id}`), token);
    }
    const res = await list(token);
    expect(res.body.reminders).toEqual([]);
  });

  test('validates input', async () => {
    const { token } = await createUser();
    const post = (b) => auth(request(app).post('/api/reminders'), token).send(b);
    expect((await post({ mealType: 'brunch', hour: 8, minute: 0 })).status).toBe(400);
    expect((await post({ mealType: 'lunch', hour: 24, minute: 0 })).status).toBe(400);
    expect((await post({ mealType: 'lunch', hour: 12, minute: 60 })).status).toBe(400);
    expect((await post({ mealType: 'lunch', hour: 12, minute: 0, enabled: 'yes' })).status).toBe(400);
    const badId = await auth(request(app).patch('/api/reminders/not-an-id'), token).send({ enabled: true });
    expect(badId.status).toBe(400);
  });

  test('at most 20 reminders', async () => {
    const { token } = await createUser();
    await list(token); // 4 defaults
    for (let i = 0; i < 16; i += 1) {
      await auth(request(app).post('/api/reminders'), token).send({ mealType: 'snack', hour: 10, minute: i });
    }
    const res = await auth(request(app).post('/api/reminders'), token).send({ mealType: 'snack', hour: 11, minute: 0 });
    expect(res.status).toBe(400);
    expect(res.body.message).toMatch(/at most 20/);
  });
});

describe('isolation and account deletion', () => {
  test("another user's reminder is 404", async () => {
    const a = await createUser();
    const b = await createUser();
    const { body } = await list(a.token);
    const id = body.reminders[0].id;
    const res = await auth(request(app).patch(`/api/reminders/${id}`), b.token).send({ enabled: true });
    expect(res.status).toBe(404);
    const del = await auth(request(app).delete(`/api/reminders/${id}`), b.token);
    expect(del.status).toBe(404);
  });

  test("DELETE /api/users/me removes only that user's reminders", async () => {
    const a = await createUser();
    const b = await createUser();
    await list(a.token);
    await list(b.token);
    expect((await auth(request(app).delete('/api/users/me'), a.token)).status).toBe(200);
    expect(await ReminderList.countDocuments({ userId: a.user._id })).toBe(0);
    expect(await ReminderList.countDocuments({ userId: b.user._id })).toBe(1);
  });
});

describe('notification settings', () => {
  const put = (token, body) => auth(request(app).put('/api/reminders/settings'), token).send(body);

  test('a new user has everything switched on', async () => {
    const { token } = await createUser();
    const res = await list(token);
    expect(res.body.settings).toEqual({ notificationsEnabled: true, mealReminders: true, birthdayWish: true, workoutReminders: true });
  });

  test('turning a switch off only pauses: the reminders keep their own on/off and time', async () => {
    const { token } = await createUser();
    const first = (await list(token)).body.reminders[0];
    await auth(request(app).patch(`/api/reminders/${first.id}`), token).send({ enabled: true });

    const off = await put(token, { notificationsEnabled: false });
    expect(off.status).toBe(200);
    expect(off.body.settings).toEqual({ notificationsEnabled: false, mealReminders: true, birthdayWish: true, workoutReminders: true });
    expect(off.body.reminders.find((r) => r.id === first.id).enabled).toBe(true);

    const back = await put(token, { notificationsEnabled: true });
    expect(back.body.settings.notificationsEnabled).toBe(true);
    expect(back.body.reminders.find((r) => r.id === first.id)).toMatchObject({ enabled: true, hour: 8, minute: 30 });
  });

  test('only the switches sent change, and they are remembered', async () => {
    const { token } = await createUser();
    await put(token, { birthdayWish: false });
    await put(token, { mealReminders: false });
    const res = await list(token);
    expect(res.body.settings).toEqual({ notificationsEnabled: true, mealReminders: false, birthdayWish: false, workoutReminders: true });
  });

  test('lists saved before the settings existed read as all on', async () => {
    const { user, token } = await createUser();
    await ReminderList.collection.insertOne({ userId: user._id, reminders: [] });
    const res = await list(token);
    expect(res.body.settings).toEqual({ notificationsEnabled: true, mealReminders: true, birthdayWish: true, workoutReminders: true });
  });

  test('400 for a non-boolean, 401 without a token, and one user does not change another', async () => {
    const a = await createUser();
    const b = await createUser();
    expect((await put(a.token, { mealReminders: 'no' })).status).toBe(400);
    expect((await request(app).put('/api/reminders/settings').send({ birthdayWish: false })).status).toBe(401);

    await put(a.token, { notificationsEnabled: false });
    expect((await list(b.token)).body.settings.notificationsEnabled).toBe(true);
  });
});

describe('workout reminder', () => {
  test('a list from before it existed gets it once, OFF; deleting it keeps it deleted', async () => {
    const { user, token } = await createUser();
    await ReminderList.collection.insertOne({
      userId: user._id,
      reminders: [{ _id: new (require('mongoose').Types.ObjectId)(), mealType: 'lunch', hour: 13, minute: 0, enabled: true }],
    });
    const first = await list(token);
    expect(first.body.reminders.map((r) => [r.mealType, r.enabled])).toEqual([
      ['lunch', true],
      ['workout', false],
    ]);
    const workout = first.body.reminders[1];
    await auth(request(app).delete(`/api/reminders/${workout.id}`), token);
    expect((await list(token)).body.reminders.map((r) => r.mealType)).toEqual(['lunch']);
  });

  test('has its own switch', async () => {
    const { token } = await createUser();
    const res = await auth(request(app).put('/api/reminders/settings'), token).send({ workoutReminders: false });
    expect(res.body.settings).toMatchObject({ workoutReminders: false, mealReminders: true });
  });
});
