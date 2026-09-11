// Mock the Gemini wrapper so no test makes a real API call.
jest.mock('../services/geminiClient', () => ({
  generateJson: jest.fn(),
  generateText: jest.fn(),
  MODEL: 'gemini-2.5-flash-test',
}));

const mongoose = require('mongoose');
const { connect, closeDatabase, clearDatabase } = require('./testDb');
const MealLog = require('../models/MealLog');
const User = require('../models/User');
const geminiClient = require('../services/geminiClient');
const {
  getMealLogSummary,
  getMealLogPattern,
  queryMealHistory,
  searchFoodDatabase,
  resolveRange,
  classifyIntent,
  gatherContext,
  respondToMessage,
  validateProfileUpdate,
  classifyConfirmResponse,
  handleConfirmationResponse,
} = require('../services/chatService');

beforeAll(async () => connect());
afterEach(async () => {
  await clearDatabase();
  jest.clearAllMocks();
});
afterAll(async () => closeDatabase());

const USER = new mongoose.Types.ObjectId();
const OTHER = new mongoose.Types.ObjectId();

const seedMeal = (over = {}) =>
  MealLog.create({
    userId: USER,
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

/// Most recent date (UTC noon) with the given PKT day-of-week, going back
/// at most `maxBack` days — keeps weekend/weekday pattern tests deterministic.
const recentDateWithDow = (targetDow, maxBack = 25) => {
  for (let back = 1; back <= maxBack; back += 1) {
    const d = new Date(Date.now() - back * 24 * 60 * 60 * 1000);
    const pktNoon = new Date(`${new Date(d.getTime() + 5 * 3600 * 1000).toISOString().slice(0, 10)}T12:00:00+05:00`);
    if (pktNoon.getUTCDay() === targetDow) return pktNoon;
  }
  throw new Error('no matching day found');
};

describe('searchFoodDatabase (dummy dataset)', () => {
  test('matches a dish by name substring', () => {
    const hits = searchFoodDatabase('biryani');
    expect(hits.some((f) => f.name === 'Chicken Biryani')).toBe(true);
    expect(hits[0]).toHaveProperty('calories');
  });

  test('returns [] for no match and for empty input', () => {
    expect(searchFoodDatabase('zzz-not-a-food')).toEqual([]);
    expect(searchFoodDatabase('')).toEqual([]);
  });
});

describe('getMealLogSummary (real)', () => {
  test('sums calories/macros and counts logged days for today', async () => {
    await seedMeal({ calories: 400, protein: 10, carbs: 50, fats: 12 });
    await seedMeal({ calories: 600, protein: 30, carbs: 40, fats: 20, mealType: 'dinner' });

    const summary = await getMealLogSummary(USER, resolveRange('today'));

    expect(summary.periodLabel).toBe('today');
    expect(summary.totals.calories).toBe(1000);
    expect(summary.totals.protein).toBe(40);
    expect(summary.mealCount).toBe(2);
    expect(summary.loggedDays).toBe(1);
    expect(summary.dailyAverageCalories).toBe(1000);
  });

  test("does not include another user's meals", async () => {
    await MealLog.create({
      userId: OTHER,
      dishName: 'Not Mine',
      portionSize: 'medium',
      estimatedGrams: 200,
      calories: 999,
      mealType: 'lunch',
      loggedAt: new Date(),
    });

    const summary = await getMealLogSummary(USER, resolveRange('today'));
    expect(summary.totals.calories).toBe(0);
    expect(summary.mealCount).toBe(0);
  });
});

describe('getMealLogPattern (real)', () => {
  test('separates weekday and weekend calorie averages', async () => {
    const saturday = recentDateWithDow(6);
    const sunday = recentDateWithDow(0);
    const monday = recentDateWithDow(1);
    const wednesday = recentDateWithDow(3);

    await seedMeal({ loggedAt: saturday, calories: 3000 });
    await seedMeal({ loggedAt: sunday, calories: 3000 });
    await seedMeal({ loggedAt: monday, calories: 1000 });
    await seedMeal({ loggedAt: wednesday, calories: 1000 });

    const pattern = await getMealLogPattern(USER, 4);

    expect(pattern.weekendAverageCalories).toBe(3000);
    expect(pattern.weekdayAverageCalories).toBe(1000);
    expect(pattern.loggedDays).toBe(4);
  });

  test('reports "not enough data" trend with too few logged days', async () => {
    await seedMeal({ calories: 500 });
    const pattern = await getMealLogPattern(USER, 4);
    expect(pattern.trend).toBe('not enough data');
  });
});

describe('queryMealHistory (real)', () => {
  test('counts and finds the highest-calorie match for a dish filter', async () => {
    await seedMeal({ dishName: 'Chicken Biryani', calories: 500 });
    await seedMeal({ dishName: 'Chicken Biryani', calories: 900 });
    await seedMeal({ dishName: 'Beef Biryani', calories: 700 });
    await seedMeal({ dishName: 'Daal Chawal', calories: 300 });

    const result = await queryMealHistory(USER, {
      dishNames: ['biryani'],
      range: resolveRange('month'),
    });

    expect(result.count).toBe(3); // both biryanis + beef biryani
    expect(result.highestCalorieMeal.calories).toBe(900);
    expect(result.totalCalories).toBe(2100);
  });

  test('with no dish filter, counts everything in range', async () => {
    await seedMeal({ calories: 100 });
    await seedMeal({ calories: 200 });
    const result = await queryMealHistory(USER, { range: resolveRange('month') });
    expect(result.count).toBe(2);
    expect(result.totalCalories).toBe(300);
  });
});

describe('classifyIntent (Gemini call #1, mocked)', () => {
  test('normalises a valid classifier response', async () => {
    geminiClient.generateJson.mockResolvedValue({
      intent: 'history-query',
      dishNames: ['biryani'],
      dateRange: 'week',
      needsMealData: true,
    });

    const c = await classifyIntent('how many times did I eat biryani this week?');
    expect(c.intent).toBe('history-query');
    expect(c.dishNames).toEqual(['biryani']);
    expect(c.dateRange).toBe('week');
  });

  test('falls back to general-chitchat when the classifier call fails', async () => {
    geminiClient.generateJson.mockRejectedValue(new Error('gemini down'));

    const c = await classifyIntent('hello');
    expect(c.intent).toBe('general-chitchat');
    expect(c.needsMealData).toBe(false);
  });

  test('coerces an unknown intent value to general-chitchat', async () => {
    geminiClient.generateJson.mockResolvedValue({ intent: 'make-me-a-sandwich', dishNames: [] });
    const c = await classifyIntent('nonsense');
    expect(c.intent).toBe('general-chitchat');
  });
});

describe('gatherContext dispatch', () => {
  test('history-query intent pulls real queryMealHistory data', async () => {
    await seedMeal({ dishName: 'Chicken Biryani', calories: 800 });
    const ctx = await gatherContext(USER, {
      intent: 'history-query',
      dishNames: ['biryani'],
      dateRange: 'month',
    });
    expect(ctx.historyQuery.count).toBe(1);
  });

  test('lookup intent uses the dummy food database, no meal query', async () => {
    const ctx = await gatherContext(USER, {
      intent: 'lookup',
      dishNames: ['gulab jamun'],
      dateRange: null,
    });
    expect(ctx.foodDatabase[0].matches.some((f) => f.name === 'Gulab Jamun')).toBe(true);
  });
});

describe('respondToMessage (full pipeline, mocked Gemini)', () => {
  test('classifies, retrieves real data, and returns the generated reply', async () => {
    await seedMeal({ dishName: 'Chicken Biryani', calories: 700 });
    await seedMeal({ dishName: 'Chicken Biryani', calories: 500 });

    geminiClient.generateJson.mockResolvedValue({
      intent: 'history-query',
      dishNames: ['biryani'],
      dateRange: 'month',
      needsMealData: true,
    });
    geminiClient.generateText.mockResolvedValue('Aapne is mahine 2 baar biryani khaya.');

    const { reply, classification, context } = await respondToMessage({
      userId: USER,
      message: 'how many times did I eat biryani this month?',
    });

    expect(reply).toBe('Aapne is mahine 2 baar biryani khaya.');
    expect(classification.intent).toBe('history-query');
    expect(context.historyQuery.count).toBe(2);
    // The reply prompt must have been given the retrieved context.
    const promptArg = geminiClient.generateText.mock.calls[0][0].prompt;
    expect(promptArg).toContain('historyQuery');
  });

  test('propagates a reply-generation failure', async () => {
    geminiClient.generateJson.mockResolvedValue({
      intent: 'general-chitchat',
      dishNames: [],
      dateRange: null,
      needsMealData: false,
    });
    geminiClient.generateText.mockRejectedValue(new Error('gemini 500'));

    await expect(respondToMessage({ userId: USER, message: 'hi' })).rejects.toThrow('gemini 500');
  });
});

describe('app_help intent', () => {
  test('gatherContext does no retrieval at all for app_help', async () => {
    await seedMeal({ calories: 500 }); // present, but must be ignored
    const ctx = await gatherContext(USER, { intent: 'app_help', dishNames: [], dateRange: null, needsMealData: false });
    expect(ctx).toEqual({ intent: 'app_help' });
  });

  test('respondToMessage answers from static app-knowledge, no meal data in the prompt', async () => {
    geminiClient.generateJson.mockResolvedValue({
      intent: 'app_help',
      dishNames: [],
      dateRange: null,
      needsMealData: false,
    });
    geminiClient.generateText.mockResolvedValue(
      'Photo se log karne ke liye: camera icon dabayein, plate ki photo lein, NutriX dish pehchan kar calories nikalti hai.'
    );

    const { reply, context } = await respondToMessage({
      userId: USER,
      message: 'Photo se food kaise log karte hain?',
    });

    expect(reply).toContain('Photo se log karne ke liye');
    expect(context).toEqual({ intent: 'app_help' });

    // The system prompt (not the per-message context) carries the feature
    // knowledge — assert it's actually present so app_help has something
    // real to answer from.
    const systemArg = geminiClient.generateText.mock.calls[0][0].system;
    expect(systemArg).toContain('EfficientNet');
    expect(systemArg).toContain('Manual Log');
    expect(systemArg).toContain('Nutrition Insights');
  });
});

describe('validateProfileUpdate', () => {
  const fakeUser = { weight: 68, height: 170, age: 25, targetWeight: 65, activityLevel: 'light', goal: 'lose_weight' };

  test('accepts an in-bounds numeric value and reports the old value', () => {
    const v = validateProfileUpdate('weight', 70, fakeUser);
    expect(v).toMatchObject({ valid: true, field: 'weight', oldValue: 68, newValue: 70 });
  });

  test('rounds age to a whole number', () => {
    const v = validateProfileUpdate('age', 25.6, fakeUser);
    expect(v).toMatchObject({ valid: true, newValue: 26 });
  });

  test.each([
    ['weight', 10], // below 20
    ['weight', 350], // above 300
    ['targetWeight', 5],
    ['height', 40], // below 50
    ['age', 0],
    ['age', 150],
  ])('rejects an out-of-bounds %s value (%d)', (field, value) => {
    const v = validateProfileUpdate(field, value, fakeUser);
    expect(v.valid).toBe(false);
    expect(v.field).toBe(field);
    expect(v.reason).toBeTruthy();
  });

  test('height has no upper bound (matches the Setup screen)', () => {
    const v = validateProfileUpdate('height', 250, fakeUser);
    expect(v.valid).toBe(true);
  });

  test('accepts a valid enum value for activityLevel/goal (case-insensitive)', () => {
    expect(validateProfileUpdate('activityLevel', 'Moderate', fakeUser)).toMatchObject({
      valid: true,
      newValue: 'moderate',
    });
    expect(validateProfileUpdate('goal', 'gain_weight', fakeUser)).toMatchObject({
      valid: true,
      newValue: 'gain_weight',
    });
  });

  test('rejects an invalid enum value', () => {
    const v = validateProfileUpdate('activityLevel', 'extreme', fakeUser);
    expect(v.valid).toBe(false);
    expect(v.reason).toContain('sedentary');
  });

  test('rejects a non-numeric value for a numeric field', () => {
    const v = validateProfileUpdate('weight', 'heavy', fakeUser);
    expect(v.valid).toBe(false);
    expect(v.reason).toContain('number');
  });

  test('rejects an unrecognized field', () => {
    const v = validateProfileUpdate('email', 'x@y.com', fakeUser);
    expect(v.valid).toBe(false);
  });

  test('rejects a null field (classifier found nothing to update)', () => {
    const v = validateProfileUpdate(null, 70, fakeUser);
    expect(v.valid).toBe(false);
  });
});

describe('classifyConfirmResponse', () => {
  test.each(['haan', 'Haan!', 'yes', 'confirm karo', 'ok', 'theek hai', 'bilkul kar do'])(
    '"%s" -> yes',
    (msg) => {
      expect(classifyConfirmResponse(msg)).toBe('yes');
    }
  );

  test.each(['nahi', 'No thanks', 'cancel', 'mat karo', 'rehne do'])('"%s" -> no', (msg) => {
    expect(classifyConfirmResponse(msg)).toBe('no');
  });

  test.each(['what is the weather today', 'kya matlab', '', 'kal batana'])('"%s" -> unclear', (msg) => {
    expect(classifyConfirmResponse(msg)).toBe('unclear');
  });

  test('a word merely containing "no" as a substring is not misread as negative', () => {
    // Regression guard for a naive .includes('no') implementation.
    expect(classifyConfirmResponse('normal hai sab kuch')).toBe('unclear');
  });
});

describe('respondToMessage — profile_update (detect + validate, no DB write yet)', () => {
  let user;
  beforeEach(async () => {
    user = await User.create({
      name: 'Setup Test',
      email: `profile-update-${Date.now()}@nutrix.com`,
      password: 'irrelevant',
      weight: 68,
      height: 170,
      age: 25,
      targetWeight: 65,
      activityLevel: 'light',
      goal: 'lose_weight',
    });
  });

  test('a valid update produces a confirmation prompt and a pendingUpdate, no Gemini reply-call', async () => {
    geminiClient.generateJson.mockResolvedValue({
      intent: 'profile_update',
      dishNames: [],
      dateRange: null,
      needsMealData: false,
      updateField: 'weight',
      updateValue: 70,
    });

    const result = await respondToMessage({ userId: user._id, user, message: 'mera weight 70kg kar do' });

    expect(result.reply).toContain('Confirm');
    expect(result.reply).toContain('68');
    expect(result.reply).toContain('70');
    expect(result.pendingUpdate).toEqual({ field: 'weight', oldValue: 68, newValue: 70 });
    expect(geminiClient.generateText).not.toHaveBeenCalled();

    // Nothing written to the DB yet — confirmation is still pending.
    const reloaded = await User.findById(user._id);
    expect(reloaded.weight).toBe(68);
  });

  test('an invalid update is rejected with no pendingUpdate', async () => {
    geminiClient.generateJson.mockResolvedValue({
      intent: 'profile_update',
      dishNames: [],
      dateRange: null,
      needsMealData: false,
      updateField: 'weight',
      updateValue: 900,
    });

    const result = await respondToMessage({ userId: user._id, user, message: 'mera weight 900kg kar do' });

    expect(result.pendingUpdate).toBeNull();
    expect(result.reply).toContain('nahi ho saka');
    expect(geminiClient.generateText).not.toHaveBeenCalled();
  });
});

describe('handleConfirmationResponse (the confirm turn — no Gemini call)', () => {
  let user;
  const pending = { field: 'weight', oldValue: 68, newValue: 70 };

  beforeEach(async () => {
    user = await User.create({
      name: 'Confirm Test',
      email: `confirm-${Date.now()}@nutrix.com`,
      password: 'irrelevant',
      weight: 68,
    });
  });

  test('a "yes" applies the update and persists it', async () => {
    const outcome = await handleConfirmationResponse({ user, pending, message: 'haan' });

    expect(outcome.clearPending).toBe(true);
    expect(outcome.reply).toContain('Done');
    const reloaded = await User.findById(user._id);
    expect(reloaded.weight).toBe(70);
    expect(geminiClient.generateJson).not.toHaveBeenCalled();
    expect(geminiClient.generateText).not.toHaveBeenCalled();
  });

  test('a "no" cancels — nothing is written', async () => {
    const outcome = await handleConfirmationResponse({ user, pending, message: 'nahi' });

    expect(outcome.clearPending).toBe(true);
    expect(outcome.reply).toBe('Theek hai, update nahi kiya.');
    const reloaded = await User.findById(user._id);
    expect(reloaded.weight).toBe(68);
  });

  test('an unclear reply keeps the confirmation pending and asks again', async () => {
    const outcome = await handleConfirmationResponse({ user, pending, message: 'kal batana' });

    expect(outcome.clearPending).toBe(false);
    expect(outcome.reply).toContain('haan');
    const reloaded = await User.findById(user._id);
    expect(reloaded.weight).toBe(68); // untouched
  });
});
