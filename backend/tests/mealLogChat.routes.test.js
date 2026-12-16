// NutriBot logging a meal: Gemini is mocked, the food list and MealLog are real.
jest.mock('../services/geminiClient');

const request = require('supertest');
const { connect, closeDatabase, clearDatabase } = require('./testDb');
const app = require('../app');
const User = require('../models/User');
const MealLog = require('../models/MealLog');
const ManualFood = require('../models/ManualFood');
const geminiClient = require('../services/geminiClient');
const generateToken = require('../utils/generateToken');
const { mealTypeForNow } = require('../services/mealLogChat');

beforeAll(async () => connect());
afterEach(async () => clearDatabase());
afterAll(async () => closeDatabase());

const food = (dishName, urduName, extra = {}) => ({
  dishName,
  urduName,
  calories: 100,
  carbs: 10,
  protein: 5,
  fats: 2,
  ...extra,
});

let token;
let user;
beforeEach(async () => {
  geminiClient.generateJson.mockReset();
  geminiClient.generateText.mockReset();
  user = await User.create({ name: 'Meal', email: 'meal@nutrix.com', password: 'irrelevant' });
  token = generateToken(user._id);
  await ManualFood.create([
    food('Lentil soup', 'Daal'),
    food('Gulab jamun', 'Gulab Jamun', { nutrixKey: 'gulab_jamun' }),
  ]);
});

const say = (message, conversationId) =>
  request(app).post('/api/chat').set('Authorization', `Bearer ${token}`).send({ message, conversationId });
const understands = (items, mealType = 'lunch') =>
  geminiClient.generateJson.mockResolvedValueOnce({ intent: 'log_meal', items, mealType });

test('offers the meal first and saves it only after "haan"', async () => {
  understands([
    { name: 'daal', quantity: 200, unit: 'g' },
    { name: 'gulab jamun', quantity: 2, unit: null },
  ]);
  const offer = await say('lunch mein 200g daal aur 2 gulab jamun add karo');

  expect(offer.body.reply).toContain('Daal: 200 g, 200 kcal');
  expect(offer.body.reply).toContain('2 piece');
  expect(await MealLog.countDocuments()).toBe(0);

  const done = await say('haan', offer.body.conversationId);
  expect(done.body.mealsLogged).toBe(true);
  const logs = await MealLog.find({ userId: user._id }).sort({ estimatedGrams: -1 }).lean();
  expect(logs).toHaveLength(2);
  expect(logs.every((l) => l.mealType === 'lunch' && l.entryMethod === 'manual')).toBe(true);
  expect(logs[0]).toMatchObject({ dishName: 'Lentil soup', estimatedGrams: 200, calories: 200, protein: 10 });
  expect(logs[1].confirmedPortion).toMatchObject({ unit: 'piece', amount: 2 });
  // only the classifier was used; no model wrote any number
  expect(geminiClient.generateText).not.toHaveBeenCalled();
});

test('"nahi" saves nothing, and an unclear reply asks again', async () => {
  understands([{ name: 'daal', quantity: 100, unit: 'g' }]);
  const offer = await say('add 100 grams daal');
  const again = await say('hmm', offer.body.conversationId);
  expect(again.body.reply).toContain('Daal');

  await say('nahi', offer.body.conversationId);
  await say('yes', offer.body.conversationId).then(() => {});
  expect(await MealLog.countDocuments()).toBe(0);
});

test('asks for a missing amount or unknown food instead of guessing', async () => {
  understands([
    { name: 'daal', quantity: null, unit: null },
    { name: 'sushi', quantity: 1, unit: 'plate' },
  ]);
  const res = await say('daal aur sushi add karo');
  expect(res.body.reply).toContain('Daal: kitna?');
  expect(res.body.reply).toContain('"sushi"');
  expect(await MealLog.countDocuments()).toBe(0);
});

test('meal type follows the Pakistani time of day when none is said', () => {
  expect(mealTypeForNow(new Date('2026-12-16T03:00:00Z'))).toBe('breakfast'); // 08:00 PKT
  expect(mealTypeForNow(new Date('2026-12-16T08:00:00Z'))).toBe('lunch');
  expect(mealTypeForNow(new Date('2026-12-16T13:00:00Z'))).toBe('dinner');
  expect(mealTypeForNow(new Date('2026-12-16T19:00:00Z'))).toBe('snack');
});

test('"chicken biryani" finds the listed "Biryani"', async () => {
  await ManualFood.create(food('Biryani', 'Biryani', { nutrixKey: 'biryani' }));
  understands([{ name: 'chicken biryani', quantity: 1, unit: 'plate' }]);
  const res = await say('1 plate chicken biryani add karo');
  expect(res.body.reply).toContain('Biryani: 1 plate (392 g)');
});

test.each(['haan lekin dinner mein', 'nahi, 3 gulab jamun karo'])(
  '"%s" does not save the old offer; a new one is made',
  async (change) => {
    understands([{ name: 'gulab jamun', quantity: 2, unit: null }]);
    const offer = await say('add 2 gulab jamun to lunch');
    understands([{ name: 'gulab jamun', quantity: 3, unit: null }], 'dinner');
    const second = await say(change, offer.body.conversationId);

    expect(second.body.reply).toContain('**dinner**');
    expect(second.body.reply).toContain('3 piece');
    expect(await MealLog.countDocuments()).toBe(0);

    await say('haan', offer.body.conversationId);
    const logs = await MealLog.find().lean();
    expect(logs).toHaveLength(1);
    expect(logs[0]).toMatchObject({ mealType: 'dinner', estimatedGrams: 135 });
  }
);

test('plural names are found ("boiled eggs")', async () => {
  await ManualFood.create(food('Boiled egg (Ubla anda)', 'Boiled Egg', { nutrixKey: 'boiled_egg' }));
  understands([{ name: 'boiled eggs', quantity: 2, unit: null }]);
  const res = await say('2 boiled eggs add karo');
  expect(res.body.reply).toContain('Boiled Egg: 2 piece (100 g)');
});
