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

  expect(offer.body.reply).toMatch(/^Lunch mein yeh add kar doon\?/);
  expect(offer.body.reply).toContain('• 200 g Daal (200 g), 200 kcal');
  // the app shows these as two buttons under the question
  expect(offer.body.confirm).toEqual({ yes: 'Haan, add karo', no: 'Nahi' });
  expect(offer.body.reply).toContain('2 pieces Gulab Jamun');
  expect(offer.body.reply).not.toMatch(/\*|"|—/); // plain text: no stars, quotes or dashes
  expect(await MealLog.countDocuments()).toBe(0);

  const done = await say('haan', offer.body.conversationId);
  expect(done.body.mealsLogged).toBe(true);
  expect(done.body.confirm).toBeNull(); // nothing left to answer
  expect(done.body.reply).toMatch(/^Ho gaya! 200 g Daal aur 2 pieces Gulab Jamun \(\d+ kcal\) aap ke lunch mein add kar diya\.$/);
  const logs = await MealLog.find({ userId: user._id }).sort({ estimatedGrams: -1 }).lean();
  expect(logs).toHaveLength(2);
  expect(logs.every((l) => l.mealType === 'lunch' && l.entryMethod === 'manual')).toBe(true);
  expect(logs[0]).toMatchObject({ dishName: 'Lentil soup', estimatedGrams: 200, calories: 200, protein: 10 });
  expect(logs[1].confirmedPortion).toMatchObject({ unit: 'piece', amount: 2 });
  // only the classifier was used; no model wrote any number
  expect(geminiClient.generateText).not.toHaveBeenCalled();
});

test('tapping the "Haan, add karo" button saves the meal', async () => {
  understands([{ name: 'daal', quantity: 150, unit: 'g' }]);
  const offer = await say('lunch mein 150g daal add karo');
  const done = await say(offer.body.confirm.yes, offer.body.conversationId);
  expect(done.body.mealsLogged).toBe(true);
  expect(await MealLog.countDocuments()).toBe(1);
});

test('tapping "Nahi" saves nothing', async () => {
  understands([{ name: 'daal', quantity: 150, unit: 'g' }]);
  const offer = await say('lunch mein 150g daal add karo');
  const done = await say(offer.body.confirm.no, offer.body.conversationId);
  expect(done.body.reply).toBe('Theek hai, kuch add nahi kiya.');
  expect(await MealLog.countDocuments()).toBe(0);
});

test('"nahi" saves nothing, and an unclear reply asks again', async () => {
  understands([{ name: 'daal', quantity: 100, unit: 'g' }]);
  const offer = await say('add 100 grams daal');
  const again = await say('hmm', offer.body.conversationId);
  expect(again.body.reply).toContain('Daal');
  expect(offer.body.confirm).toEqual({ yes: 'Yes, add it', no: 'No' }); // asked in English
  expect(again.body.confirm).toEqual({ yes: 'Yes, add it', no: 'No' }); // still waiting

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
  expect(res.body.reply).toContain('Daal kitna tha?');
  expect(res.body.reply).toContain('sushi food list mein nahi mila');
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
  expect(res.body.reply).toContain('1 plate Biryani (392 g');
});

test('"nahi, 3 gulab jamun karo" does not save the old offer; a new one is made', async () => {
  understands([{ name: 'gulab jamun', quantity: 2, unit: null }]);
  const offer = await say('add 2 gulab jamun to lunch');
  understands([{ name: 'gulab jamun', quantity: 3, unit: null }], 'dinner');
  const second = await say('nahi, 3 gulab jamun karo', offer.body.conversationId);

  expect(second.body.reply).toContain('Dinner');
  expect(second.body.reply).toContain('3 pieces');
  expect(await MealLog.countDocuments()).toBe(0);

  await say('haan', offer.body.conversationId);
  const logs = await MealLog.find().lean();
  expect(logs).toHaveLength(1);
  expect(logs[0]).toMatchObject({ mealType: 'dinner', estimatedGrams: 135 });
});

test.each(['nahi snack mein add kar do aur 2 pieces', 'haan lekin snack mein'])(
  '"%s" corrects the offer and saves it at once, without asking again',
  async (change) => {
    understands([{ name: 'gulab jamun', quantity: 2, unit: null }], 'lunch');
    const offer = await say('lunch mein 2 gulab jamun add karo');
    expect(offer.body.reply).toContain('Lunch');

    understands([{ name: 'gulab jamun', quantity: 2, unit: null }], 'snack');
    const second = await say(change, offer.body.conversationId);

    expect(second.body.mealsLogged).toBe(true);
    expect(second.body.reply).toMatch(/^Ho gaya! 2 pieces Gulab Jamun \(\d+ kcal\) aap ke snack mein add kar diya\.$/);
    const logs = await MealLog.find().lean();
    expect(logs).toHaveLength(1);
    expect(logs[0]).toMatchObject({ mealType: 'snack' });

    // Nothing is left waiting: a later "haan" adds nothing more.
    understands([], null);
    await say('haan', offer.body.conversationId);
    expect(await MealLog.countDocuments()).toBe(1);
  }
);

test('"snack mein add mat karo" is not an instruction to save', async () => {
  understands([{ name: 'gulab jamun', quantity: 2, unit: null }], 'lunch');
  const offer = await say('lunch mein 2 gulab jamun add karo');
  understands([{ name: 'gulab jamun', quantity: 2, unit: null }], 'snack');
  const second = await say('nahi, snack mein bhi add mat karo', offer.body.conversationId);
  expect(second.body.mealsLogged).toBe(false);
  expect(await MealLog.countDocuments()).toBe(0);
});

test('plural names are found ("boiled eggs")', async () => {
  await ManualFood.create(food('Boiled egg (Ubla anda)', 'Boiled Egg', { nutrixKey: 'boiled_egg' }));
  understands([{ name: 'boiled eggs', quantity: 2, unit: null }]);
  const res = await say('2 boiled eggs add karo');
  expect(res.body.reply).toContain('2 pieces Boiled Egg (100 g');
});
