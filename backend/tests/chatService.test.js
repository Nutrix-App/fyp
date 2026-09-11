// Mock the Gemini wrapper so no test makes a real API call.
jest.mock('../services/geminiClient', () => ({
  generateJson: jest.fn(),
  generateText: jest.fn(),
  MODEL: 'gemini-2.5-flash-test',
}));

const mongoose = require('mongoose');
const { connect, closeDatabase, clearDatabase } = require('./testDb');
const MealLog = require('../models/MealLog');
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
