// Export Report: diet report PDF (GET /api/reports/export) and the same PDF
// emailed to the account (POST /api/reports/email).
jest.mock('../utils/sendEmail', () => jest.fn());

const request = require('supertest');
const { connect, closeDatabase, clearDatabase } = require('./testDb');
const app = require('../app');
const User = require('../models/User');
const MealLog = require('../models/MealLog');
const generateToken = require('../utils/generateToken');
const sendEmail = require('../utils/sendEmail');
const { parseDateOnly } = require('../utils/age');
const { historyNotice, buildReport, renderReportPdf, reportFileName } = require('../services/reportService');

const DAY = 24 * 60 * 60 * 1000;

beforeAll(async () => connect());
afterEach(async () => {
  sendEmail.mockReset();
  await clearDatabase();
});
afterAll(async () => closeDatabase());

let counter = 0;
const createUser = async (extra = {}) => {
  counter += 1;
  const user = await User.create({
    name: 'Report User',
    email: `report${counter}@nutrix.com`,
    password: 'x',
    gender: 'female',
    dateOfBirth: parseDateOnly('2000-06-01'),
    height: 165,
    weight: 60,
    targetWeight: 58,
    activityLevel: 'light',
    goal: 'maintain_weight',
    ...extra,
  });
  return { user, token: generateToken(user._id) };
};
const auth = (req, token) => req.set('Authorization', `Bearer ${token}`);

const logMeal = (userId, daysAgo, extra = {}) =>
  MealLog.create({
    userId,
    dishName: 'Chicken Biryani',
    portionSize: 'medium',
    estimatedGrams: 300,
    calories: 500,
    protein: 25,
    carbs: 60,
    fats: 18,
    mealType: 'lunch',
    loggedAt: new Date(Date.now() - daysAgo * DAY),
    ...extra,
  });

// supertest: collect a binary body as a Buffer.
const binary = (res, cb) => {
  const chunks = [];
  res.on('data', (c) => chunks.push(c));
  res.on('end', () => cb(null, Buffer.concat(chunks)));
};

describe('the note when the meal history is shorter than the period (from the first logged meal)', () => {
  const today = '2026-12-14';

  test('a week: no note with 7+ days of history; a note with fewer or none', () => {
    expect(historyNotice('week', '2026-12-08', today)).toBeNull(); // 7 days
    expect(historyNotice('week', '2026-12-13', today)).toBe(
      'Your meal history starts 13 Dec 2026 (2 days), so this report covers those 2 days, not the full 7 days.'
    );
    expect(historyNotice('week', null, today)).toMatch(/haven't logged any meals yet, so this report has no meals/);
  });

  test('a month: 30 days of history, counting both ends', () => {
    expect(historyNotice('month', '2026-11-15', today)).toBeNull(); // 30 days
    expect(historyNotice('month', '2026-11-16', today)).toMatch(/starts 16 Nov 2026 \(29 days\).*not the full 30 days/);
  });

  test('a year: 365 days of history', () => {
    expect(historyNotice('year', '2025-12-15', today)).toBeNull(); // 365 days
    expect(historyNotice('year', '2026-08-21', today)).toMatch(/starts 21 Aug 2026 \(116 days\).*not the full 12 months/);
    expect(historyNotice('year', '2026-12-14', today)).toMatch(/\(1 day\), so this report covers those 1 day/);
  });
});

describe('buildReport', () => {
  const today = '2026-12-14';
  const at = (day, hhmm) => new Date(`${day}T${hhmm}:00+05:00`);
  const user = {
    name: 'Ayesha',
    email: 'a@nutrix.com',
    gender: 'female',
    age: 20,
    dateOfBirth: parseDateOnly('2000-06-01'),
    height: 160,
    weight: 64,
    targetWeight: 60,
    activityLevel: 'light',
    goal: 'lose_weight',
  };
  const meal = (day, hhmm, mealType, dishName, calories, extra = {}) => ({
    loggedAt: at(day, hhmm),
    mealType,
    dishName,
    calories,
    estimatedGrams: 100,
    protein: 10,
    carbs: 20,
    fats: 5,
    ...extra,
  });

  test('profile, goals, totals and averages per logged day', () => {
    const r = buildReport({
      user,
      period: 'week',
      today,
      meals: [
        meal('2026-12-14', '13:00', 'lunch', 'Chicken Biryani', 600),
        meal('2026-12-14', '08:30', 'breakfast', 'Paratha', 300),
        meal('2026-12-12', '20:00', 'dinner', 'chicken biryani ', 500),
      ],
    });

    expect(r.fromDate).toBe('2026-12-08');
    expect(r.toDate).toBe(today);
    expect(r.profile.age).toBe(26);
    expect(r.profile.dateOfBirth).toBe('2000-06-01');
    expect(r.profile.bmi).toBe(25);
    expect(r.profile.bmiCategory).toBe('Overweight');
    expect(r.goals.calorieGoal).toBeGreaterThan(0);

    expect(r.summary.mealCount).toBe(3);
    expect(r.summary.daysLogged).toBe(2);
    expect(r.summary.totals.calories).toBe(1400);
    expect(r.summary.averagePerLoggedDay.calories).toBe(700);

    // Oldest first, PKT time.
    expect(r.meals.map((m) => [m.date, m.time])).toEqual([
      ['2026-12-12', '20:00'],
      ['2026-12-14', '08:30'],
      ['2026-12-14', '13:00'],
    ]);
    expect(r.dayRows.map((d) => [d.date, d.calories, d.mealCount])).toEqual([
      ['2026-12-12', 500, 1],
      ['2026-12-14', 900, 2],
    ]);
    // Same food with different case/spacing counts as one (named as first logged).
    expect(r.topFoods[0]).toEqual({ name: 'chicken biryani', count: 2, calories: 1100 });
    expect(r.byMealType.find((m) => m.mealType === 'lunch')).toEqual({ mealType: 'lunch', count: 1, calories: 600 });
    expect(r.monthRows).toBeNull();
  });

  test('a meal at 23:30 PKT stays on its own PKT day', () => {
    const r = buildReport({ user, period: 'week', today, meals: [meal('2026-12-13', '23:30', 'snack', 'Chai', 90)] });
    expect(r.meals[0].date).toBe('2026-12-13');
  });

  test('days over the calorie goal are counted', () => {
    const r = buildReport({
      user,
      period: 'week',
      today,
      meals: [meal('2026-12-13', '13:00', 'lunch', 'Big', 5000), meal('2026-12-14', '13:00', 'lunch', 'Small', 300)],
    });
    expect(r.summary.daysOverGoal).toBe(1);
    expect(r.dayRows.map((d) => d.overGoal)).toEqual([true, false]);
  });

  test('yearly report adds month by month', () => {
    const r = buildReport({
      user,
      period: 'year',
      today,
      meals: [
        meal('2026-11-02', '13:00', 'lunch', 'A', 400),
        meal('2026-11-03', '13:00', 'lunch', 'B', 600),
        meal('2026-12-01', '13:00', 'lunch', 'C', 800),
      ],
    });
    expect(r.periodLabel).toBe('Last 12 months');
    expect(r.monthRows).toEqual([
      { month: 'Nov 2026', daysLogged: 2, mealCount: 2, avgCalories: 500 },
      { month: 'Dec 2026', daysLogged: 1, mealCount: 1, avgCalories: 800 },
    ]);
  });

  test('without setup there are no goals, and nothing crashes', () => {
    const r = buildReport({ user: { name: 'New', email: 'n@x.com' }, period: 'week', today, meals: [] });
    expect(r.goals).toBeNull();
    expect(r.profile.bmi).toBeNull();
    expect(r.summary.daysOverGoal).toBeNull();
    expect(r.summary.averagePerLoggedDay.calories).toBe(0);
  });

  test('renders a real PDF, also with non-Latin food names and many pages', async () => {
    const meals = [];
    for (let d = 0; d < 30; d++) {
      const day = new Date(Date.parse('2026-11-15T00:00:00+05:00') + d * DAY).toISOString().slice(0, 10);
      for (const t of ['08:00', '13:00', '17:00', '21:00']) meals.push(meal(day, t, 'lunch', 'بریانی Biryani', 400));
    }
    const r = buildReport({ user, period: 'month', today, meals });
    const pdf = await renderReportPdf(r);
    expect(pdf.subarray(0, 5).toString()).toBe('%PDF-');
    const pages = (pdf.toString('latin1').match(/\/Type \/Page\b/g) || []).length;
    expect(pages).toBeGreaterThan(2);
    expect(reportFileName(r)).toBe('NutriX_Report_Last_30_days_2026-12-14.pdf');
  });
});

describe('GET /api/reports/export', () => {
  test('needs a token', async () => {
    const res = await request(app).get('/api/reports/export?period=week');
    expect(res.status).toBe(401);
  });

  test('rejects an unknown period', async () => {
    const { token } = await createUser();
    const res = await auth(request(app).get('/api/reports/export?period=day'), token);
    expect(res.status).toBe(400);
    expect(res.body.errors[0].msg).toBe('period must be week, month or year');
  });

  test('a weekly report downloads even for a brand-new account with no meals', async () => {
    const { token } = await createUser();
    const res = await auth(request(app).get('/api/reports/export?period=week'), token).buffer(true).parse(binary);
    expect(res.status).toBe(200);
    expect(res.headers['content-type']).toBe('application/pdf');
    expect(res.headers['content-disposition']).toMatch(/attachment; filename="NutriX_Report_Last_7_days_\d{4}-\d{2}-\d{2}\.pdf"/);
    expect(res.body.subarray(0, 5).toString()).toBe('%PDF-');
  });

  test('a monthly report with under 30 days of history still downloads, with the note', async () => {
    const { user, token } = await createUser();
    await logMeal(user._id, 5);
    const res = await auth(request(app).get('/api/reports/export?period=month'), token).buffer(true).parse(binary);
    expect(res.status).toBe(200);
    expect(res.body.subarray(0, 5).toString()).toBe('%PDF-');
    expect(decodeURIComponent(res.headers['x-report-notice'])).toMatch(/\(6 days\), so this report covers those 6 days, not the full 30 days/);
  });

  test('a monthly report works once the first meal is 29+ days back (30 days of history)', async () => {
    const { user, token } = await createUser();
    await logMeal(user._id, 29);
    await logMeal(user._id, 1);
    const res = await auth(request(app).get('/api/reports/export?period=month'), token).buffer(true).parse(binary);
    expect(res.status).toBe(200);
    expect(res.body.subarray(0, 5).toString()).toBe('%PDF-');
    expect(res.headers['x-report-notice']).toBeUndefined(); // full history: no note
  });

  test('a yearly report downloads with no meals and with a few months, each with its note', async () => {
    const { user, token } = await createUser();
    let res = await auth(request(app).get('/api/reports/export?period=year'), token).buffer(true).parse(binary);
    expect(res.status).toBe(200);
    expect(decodeURIComponent(res.headers['x-report-notice'])).toMatch(/haven't logged any meals/);

    await logMeal(user._id, 100);
    res = await auth(request(app).get('/api/reports/export?period=year'), token).buffer(true).parse(binary);
    expect(res.status).toBe(200);
    expect(res.body.subarray(0, 5).toString()).toBe('%PDF-');
    expect(decodeURIComponent(res.headers['x-report-notice'])).toMatch(/\(101 days\).*not the full 12 months/);
  });

  test("another user's older meals don't count as this user's history", async () => {
    const other = await createUser();
    await logMeal(other.user._id, 60);
    const { user, token } = await createUser();
    await logMeal(user._id, 3);
    const res = await auth(request(app).get('/api/reports/export?period=month'), token).buffer(true).parse(binary);
    expect(res.status).toBe(200);
    expect(decodeURIComponent(res.headers['x-report-notice'])).toMatch(/\(4 days\)/); // only this user's meals
  });
});

describe('POST /api/reports/email', () => {
  test("emails the PDF to the account's own address", async () => {
    const { user, token } = await createUser();
    await logMeal(user._id, 1);

    const res = await auth(request(app).post('/api/reports/email'), token).send({ period: 'week', to: 'evil@x.com' });

    expect(res.status).toBe(200);
    expect(res.body.email).toBe(user.email);
    expect(sendEmail).toHaveBeenCalledTimes(1);
    const mail = sendEmail.mock.calls[0][0];
    expect(mail.to).toBe(user.email);
    expect(mail.subject).toBe('Your NutriX diet report (Last 7 days)');
    expect(mail.html).toContain('Report User');
    expect(mail.attachments[0].contentType).toBe('application/pdf');
    expect(mail.attachments[0].filename).toMatch(/^NutriX_Report_Last_7_days_/);
    expect(mail.attachments[0].content.subarray(0, 5).toString()).toBe('%PDF-');
  });

  test('a short history still emails the report, and returns the note', async () => {
    const { token } = await createUser();
    const res = await auth(request(app).post('/api/reports/email'), token).send({ period: 'month' });
    expect(res.status).toBe(200);
    expect(res.body.notice).toMatch(/haven't logged any meals/);
    expect(sendEmail).toHaveBeenCalledTimes(1);
  });

  test('a mail-server failure is a clear 502', async () => {
    sendEmail.mockRejectedValueOnce(new Error('SMTP down'));
    jest.spyOn(console, 'error').mockImplementation(() => {});
    const { token } = await createUser();
    const res = await auth(request(app).post('/api/reports/email'), token).send({ period: 'week' });
    expect(res.status).toBe(502);
    expect(res.body.message).toMatch(/use Download/);
    console.error.mockRestore();
  });

  test('rejects a missing period', async () => {
    const { token } = await createUser();
    const res = await auth(request(app).post('/api/reports/email'), token).send({});
    expect(res.status).toBe(400);
  });
});
