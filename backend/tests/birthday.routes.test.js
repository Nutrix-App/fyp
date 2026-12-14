// Date of birth: age worked out from it (/api/users/setup, /api/users/birthday).
const request = require('supertest');
const { connect, closeDatabase, clearDatabase } = require('./testDb');
const app = require('../app');
const User = require('../models/User');
const generateToken = require('../utils/generateToken');
const { ageFromDob, parseDateOnly, dateOfBirthError, effectiveAge, adultDateOfBirthError } = require('../utils/age');
const { goalsForUser } = require('../utils/healthMetrics');
const { validateProfileUpdate } = require('../services/chatService');

beforeAll(async () => connect());
afterEach(async () => clearDatabase());
afterAll(async () => closeDatabase());

let counter = 0;
const createUser = async (extra = {}) => {
  counter += 1;
  const user = await User.create({ name: 'Bday', email: `bday${counter}@nutrix.com`, password: 'x', ...extra });
  return { user, token: generateToken(user._id) };
};
const auth = (req, token) => req.set('Authorization', `Bearer ${token}`);

describe('age from date of birth', () => {
  const dob = parseDateOnly('2000-12-14');

  test('turns a year older on the birthday itself, not the day before', () => {
    expect(ageFromDob(dob, '2026-12-13')).toBe(25);
    expect(ageFromDob(dob, '2026-12-14')).toBe(26);
    expect(ageFromDob(dob, '2027-01-01')).toBe(26);
  });

  test('a 29 February birthday counts from 1 March in other years', () => {
    const leap = parseDateOnly('2004-02-29');
    expect(ageFromDob(leap, '2026-02-28')).toBe(21);
    expect(ageFromDob(leap, '2026-03-01')).toBe(22);
  });

  test('rejects impossible, future and out-of-range dates', () => {
    expect(dateOfBirthError('2001-02-30', '2026-12-14')).toMatch(/real date/);
    expect(dateOfBirthError('14-12-2000', '2026-12-14')).toMatch(/YYYY-MM-DD/);
    expect(dateOfBirthError('2026-12-15', '2026-12-14')).toMatch(/future/);
    expect(dateOfBirthError('2026-12-01', '2026-12-14')).toMatch(/between 1 and 120/);
    expect(dateOfBirthError('1900-01-01', '2026-12-14')).toMatch(/between 1 and 120/);
    expect(dateOfBirthError('2000-12-14', '2026-12-14')).toBeNull();
    // Signup needs 18+: 17 years 364 days is out, 18 on the day is in.
    expect(adultDateOfBirthError('2008-12-15', '2026-12-14')).toMatch(/18 and older/);
    expect(adultDateOfBirthError('2008-12-14', '2026-12-14')).toBeNull();
    expect(adultDateOfBirthError('2026-12-01', '2026-12-14')).toMatch(/between 1 and 120/);
    expect(adultDateOfBirthError('2001-02-30', '2026-12-14')).toMatch(/real date/);
  });

  test('effectiveAge prefers the date of birth over a typed age', () => {
    expect(effectiveAge({ age: 30, dateOfBirth: null })).toBe(30);
    expect(effectiveAge({ age: 30, dateOfBirth: parseDateOnly('2000-01-01') })).toBe(ageFromDob(parseDateOnly('2000-01-01')));
  });

  test('calorie goals use the age from the date of birth', () => {
    const base = { height: 170, weight: 70, gender: 'female', goal: 'maintain_weight', activityLevel: 'light' };
    const older = goalsForUser({ ...base, age: 25, dateOfBirth: parseDateOnly('1966-01-01') });
    const younger = goalsForUser({ ...base, age: 25 });
    expect(older.calorieGoal).toBeLessThan(younger.calorieGoal);
  });
});

describe('PUT /api/users/setup with dateOfBirth', () => {
  const setup = {
    gender: 'female',
    dateOfBirth: '2000-06-15',
    height: 165,
    weight: 60,
    activityLevel: 'light',
    goal: 'maintain_weight',
    targetWeight: 58,
  };

  test('saves it, works out the age, and completes setup', async () => {
    const { user, token } = await createUser();
    const res = await auth(request(app).put('/api/users/setup'), token).send(setup);
    expect(res.status).toBe(200);
    const expectedAge = ageFromDob(parseDateOnly('2000-06-15'));
    expect(res.body.user).toMatchObject({ dateOfBirth: '2000-06-15', age: expectedAge, isSetupComplete: true });

    const saved = await User.findById(user._id);
    expect(saved.age).toBe(expectedAge);
    expect(saved.dateOfBirth.toISOString()).toBe('2000-06-15T00:00:00.000Z');
  });

  test('a typed age is ignored when a date of birth is sent', async () => {
    const { token } = await createUser();
    const res = await auth(request(app).put('/api/users/setup'), token).send({ ...setup, age: 99 });
    expect(res.body.user.age).toBe(ageFromDob(parseDateOnly('2000-06-15')));
  });

  test('the old age-only setup still works', async () => {
    const { token } = await createUser();
    const { dateOfBirth, ...rest } = setup;
    const res = await auth(request(app).put('/api/users/setup'), token).send({ ...rest, age: 30 });
    expect(res.status).toBe(200);
    expect(res.body.user).toMatchObject({ age: 30, dateOfBirth: null, isSetupComplete: true });
  });

  test('400 for a future or impossible date', async () => {
    const { token } = await createUser();
    const future = await auth(request(app).put('/api/users/setup'), token).send({ ...setup, dateOfBirth: '2999-01-01' });
    expect(future.status).toBe(400);
    const fake = await auth(request(app).put('/api/users/setup'), token).send({ ...setup, dateOfBirth: '2001-02-30' });
    expect(fake.status).toBe(400);
  });
});

describe('PUT /api/users/birthday', () => {
  test('401 without a token', async () => {
    expect((await request(app).put('/api/users/birthday').send({ dateOfBirth: '2000-01-01' })).status).toBe(401);
  });

  test('an older account (age only) can add a birthday; GET /me returns it', async () => {
    const { token } = await createUser({ age: 40 });
    const put = await auth(request(app).put('/api/users/birthday'), token).send({ dateOfBirth: '1990-03-10' });
    expect(put.status).toBe(200);
    expect(put.body.user.dateOfBirth).toBe('1990-03-10');

    const me = await auth(request(app).get('/api/users/me'), token);
    expect(me.body.user.dateOfBirth).toBe('1990-03-10');
    expect(me.body.user.age).toBe(ageFromDob(parseDateOnly('1990-03-10')));
  });

  test('400 when missing or invalid', async () => {
    const { token } = await createUser();
    expect((await auth(request(app).put('/api/users/birthday'), token).send({})).status).toBe(400);
    expect((await auth(request(app).put('/api/users/birthday'), token).send({ dateOfBirth: 'soon' })).status).toBe(400);
  });
});

describe('NutriBot age change', () => {
  test('is refused when the age comes from a date of birth', () => {
    const v = validateProfileUpdate('age', 30, { age: 25, dateOfBirth: parseDateOnly('2000-01-01') });
    expect(v.valid).toBe(false);
    expect(v.fromDob).toBe(true);
  });

  test('still works for an age-only account', () => {
    expect(validateProfileUpdate('age', 30, { age: 25, dateOfBirth: null }).valid).toBe(true);
  });
});
