const mongoose = require('mongoose');
const { connect, closeDatabase, clearDatabase } = require('./testDb');
const MealLog = require('../models/MealLog');

beforeAll(async () => connect());
afterEach(async () => clearDatabase());
afterAll(async () => closeDatabase());

const baseDoc = () => ({
  userId: new mongoose.Types.ObjectId(),
  dishName: 'Chicken Biryani',
  portionSize: 'medium',
  estimatedGrams: 300,
  calories: 495,
  mealType: 'lunch',
});

describe('MealLog schema validation', () => {
  test('saves successfully with all required fields', async () => {
    const meal = await MealLog.create(baseDoc());
    expect(meal._id).toBeDefined();
    expect(meal.dishName).toBe('Chicken Biryani');
  });

  test.each(['userId', 'dishName', 'portionSize', 'estimatedGrams', 'calories', 'mealType'])(
    'rejects a document missing required field "%s"',
    async (field) => {
      const doc = baseDoc();
      delete doc[field];
      await expect(MealLog.create(doc)).rejects.toThrow();
    }
  );

  test('rejects an invalid portionSize enum value', async () => {
    await expect(MealLog.create({ ...baseDoc(), portionSize: 'huge' })).rejects.toThrow();
  });

  test('rejects an invalid mealType enum value', async () => {
    await expect(MealLog.create({ ...baseDoc(), mealType: 'brunch' })).rejects.toThrow();
  });

  test.each(['small', 'medium', 'large'])('accepts portionSize "%s"', async (portionSize) => {
    const meal = await MealLog.create({ ...baseDoc(), portionSize });
    expect(meal.portionSize).toBe(portionSize);
  });

  test.each(['breakfast', 'lunch', 'dinner', 'snack'])('accepts mealType "%s"', async (mealType) => {
    const meal = await MealLog.create({ ...baseDoc(), mealType });
    expect(meal.mealType).toBe(mealType);
  });

  test('defaults protein/carbs/fats to 0 when omitted', async () => {
    const meal = await MealLog.create(baseDoc());
    expect(meal.protein).toBe(0);
    expect(meal.carbs).toBe(0);
    expect(meal.fats).toBe(0);
  });

  test('defaults isManuallyAdjusted to false', async () => {
    const meal = await MealLog.create(baseDoc());
    expect(meal.isManuallyAdjusted).toBe(false);
  });

  test('defaults confidence/foodRatio/plateDetected/imageUrl to null', async () => {
    const meal = await MealLog.create(baseDoc());
    expect(meal.confidence).toBeNull();
    expect(meal.foodRatio).toBeNull();
    expect(meal.plateDetected).toBeNull();
    expect(meal.imageUrl).toBeNull();
  });

  test('defaults loggedAt to roughly now when omitted', async () => {
    const before = Date.now();
    const meal = await MealLog.create(baseDoc());
    const after = Date.now();
    expect(meal.loggedAt.getTime()).toBeGreaterThanOrEqual(before - 1000);
    expect(meal.loggedAt.getTime()).toBeLessThanOrEqual(after + 1000);
  });

  test('accepts an explicit confidence/foodRatio/plateDetected/imageUrl/isManuallyAdjusted', async () => {
    const meal = await MealLog.create({
      ...baseDoc(),
      confidence: 92.4,
      foodRatio: 0.22,
      plateDetected: true,
      imageUrl: 'https://example.com/photo.jpg',
      isManuallyAdjusted: true,
    });
    expect(meal.confidence).toBe(92.4);
    expect(meal.foodRatio).toBe(0.22);
    expect(meal.plateDetected).toBe(true);
    expect(meal.imageUrl).toBe('https://example.com/photo.jpg');
    expect(meal.isManuallyAdjusted).toBe(true);
  });
});
