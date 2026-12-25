// NutriBot's fast path: common messages are answered by plain code, without
// waiting for Gemini. Gemini is mocked so any call to it is visible.
jest.mock('../services/geminiClient');

const request = require('supertest');
const { connect, closeDatabase, clearDatabase } = require('./testDb');
const app = require('../app');
const User = require('../models/User');
const MealLog = require('../models/MealLog');
const ManualFood = require('../models/ManualFood');
const geminiClient = require('../services/geminiClient');
const generateToken = require('../utils/generateToken');
const { quickIntent, todaySummaryReply } = require('../services/quickReply');

beforeAll(async () => connect());
afterEach(async () => clearDatabase());
afterAll(async () => closeDatabase());

let token;
let user;
beforeEach(async () => {
  geminiClient.generateJson.mockReset();
  geminiClient.generateText.mockReset();
  user = await User.create({
    name: 'Quick',
    email: 'quick@nutrix.com',
    password: 'irrelevant',
    gender: 'female',
    age: 30,
    height: 165,
    weight: 60,
    targetWeight: 60,
    activityLevel: 'light',
    goal: 'maintain_weight',
    customCalorieGoal: 1800,
  });
  token = generateToken(user._id);
  await ManualFood.create([
    { dishName: 'Gulab jamun', urduName: 'Gulab Jamun', calories: 320, carbs: 50, protein: 5, fats: 12, nutrixKey: 'gulab_jamun' },
    { dishName: 'Lentil soup', urduName: 'Daal', calories: 100, carbs: 10, protein: 5, fats: 2 },
  ]);
});

const say = (message, extra = {}) =>
  request(app).post('/api/chat').set('Authorization', `Bearer ${token}`).send({ message, ...extra });

const noGemini = () => {
  expect(geminiClient.generateJson).not.toHaveBeenCalled();
  expect(geminiClient.generateText).not.toHaveBeenCalled();
};

describe('which messages the fast path reads', () => {
  test.each([
    ['hi', 'greeting'],
    ['Assalam o Alaikum', 'greeting'],
    ['thank you so much', 'greeting'],
    ['Aaj kaisa raha?', 'today'],
    ['how did today go', 'today'],
    ['aaj kitni calories khayi', 'today'],
    ['what is my workout today?', 'workout'],
    ['aaj kaunsi exercise karni hai?', 'workout'],
    ['lunch mein 2 gulab jamun add karo', 'meal'],
    ['add 2 roti and 1 katori daal for dinner please', 'meal'],
  ])('"%s" -> %s', (message, kind) => {
    expect(quickIntent(message)).toMatchObject({ kind });
  });

  test.each([
    'aaj biryani ki kitni calories hain?', // a food question, not today's total
    'which exercise burns most calories?',
    'biryani add mat karo',
    'kya aap biryani add kar sakte hain',
    '1 plate', // answers a question: Gemini has the earlier turns
    'لنچ میں دو گلاب جامن ایڈ کر دو', // Urdu script
    'mera weight 70kg kar do',
    'Photo se food kaise log karte hain?',
    'Tell me something about protein',
  ])('"%s" goes to Gemini', (message) => {
    expect(quickIntent(message)).toBeNull();
  });

  test('reads amounts and meal types the way Gemini is asked to', () => {
    expect(quickIntent('lunch mein 200g daal aur 2 gulab jamun add karo')).toEqual({
      kind: 'meal',
      items: [
        { name: 'daal', quantity: 200, unit: 'g' },
        { name: 'gulab jamun', quantity: 2, unit: null },
      ],
      mealType: 'lunch',
    });
    expect(quickIntent('do roti dinner mein add kar do').items).toEqual([{ name: 'roti', quantity: 2, unit: null }]);
    expect(quickIntent('aadhi plate biryani lunch mein add karo').items).toEqual([{ name: 'biryani', quantity: 0.5, unit: 'plate' }]);
    expect(quickIntent('biryani 1 plate add karo').items).toEqual([{ name: 'biryani', quantity: 1, unit: 'plate' }]);
    expect(quickIntent('lunch mein aadha kilo karahi add karo').items).toEqual([{ name: 'karahi', quantity: 500, unit: 'g' }]);
    // "dal" is lentils here, not the verb; "pao" is bread, not a quarter.
    expect(quickIntent('dal chawal add karo').items).toEqual([{ name: 'dal chawal', quantity: null, unit: null }]);
    expect(quickIntent('pao bhaji add karo').items).toEqual([{ name: 'pao bhaji', quantity: null, unit: null }]);
  });
});

describe('answers without Gemini', () => {
  test('a greeting', async () => {
    const res = await say('Assalam o Alaikum');
    expect(res.status).toBe(200);
    expect(res.body.reply).toMatch(/^Wa Alaikum Assalam!/);
    noGemini();
  });

  test("today's meals against the goal", async () => {
    await MealLog.create({
      userId: user._id,
      dishName: 'Biryani',
      portionSize: 'medium',
      estimatedGrams: 300,
      calories: 500,
      protein: 20,
      carbs: 60,
      fats: 18,
      mealType: 'lunch',
    });
    const res = await say('Aaj kaisa raha?');
    expect(res.body.reply).toBe(
      'Aaj ab tak 1 cheez log hui hai, Biryani (lunch), kul taqreeban 500 kcal (protein 20 g, carbs 60 g, fats 18 g). ' +
        'Aap ka goal 1,800 kcal hai, to taqreeban 1,300 kcal baaki hain.'
    );
    noGemini();
  });

  test('nothing logged yet, in English', async () => {
    const res = await say('how did today go');
    expect(res.body.reply).toMatch(/^You haven't logged anything today yet\./);
    noGemini();
  });

  test("today's workout from the plan the app sends", async () => {
    const workout = { day: 3, focus: 'Legs', minutes: 20, exercises: ['Squats', 'Lunges'] };
    const res = await say('what is my workout today?', { workout });
    expect(res.body.reply).toBe("Today's workout (Day 3, Legs, ~20 min):\n• Squats\n• Lunges\nOpen the Exercise tab and tap Start.");
    noGemini();
  });

  test('a meal: offered, then saved after "haan"', async () => {
    const offer = await say('lunch mein 2 gulab jamun add karo');
    expect(offer.body.reply).toMatch(/^Lunch mein yeh add kar doon\?/);
    expect(offer.body.reply).toContain('2 pieces Gulab Jamun');
    expect(offer.body.confirm).toEqual({ yes: 'Haan, add karo', no: 'Nahi' });
    noGemini();

    const done = await say('haan', { conversationId: offer.body.conversationId });
    expect(done.body.mealsLogged).toBe(true);
    expect(await MealLog.countDocuments({ userId: user._id, mealType: 'lunch' })).toBe(1);
    noGemini();
  });

  test('a meal with no amount still asks how much', async () => {
    const res = await say('gulab jamun add karo');
    expect(res.body.reply).toContain('Gulab Jamun kitne pieces the?');
    noGemini();
  });
});

describe('falls back to Gemini', () => {
  test('a food the list does not have', async () => {
    geminiClient.generateJson.mockResolvedValueOnce({
      intent: 'log_meal',
      items: [{ name: 'sushi', quantity: 1, unit: 'plate' }],
      mealType: 'lunch',
    });
    const res = await say('lunch mein 1 plate sushi add karo');
    expect(geminiClient.generateJson).toHaveBeenCalledTimes(1);
    expect(res.body.reply).toContain('sushi food list mein nahi mila');
  });
});

describe('one Gemini call instead of two', () => {
  test('chit-chat: the classifier writes the reply', async () => {
    geminiClient.generateJson.mockResolvedValueOnce({
      intent: 'general-chitchat',
      needsMealData: false,
      reply: 'Protein muscles ke liye zaroori hai.',
    });
    const res = await say('Tell me something about protein');
    expect(res.body.reply).toBe('Protein muscles ke liye zaroori hai.');
    expect(geminiClient.generateJson).toHaveBeenCalledTimes(1);
    expect(geminiClient.generateText).not.toHaveBeenCalled();
  });

  test('app help: the classifier writes the reply', async () => {
    geminiClient.generateJson.mockResolvedValueOnce({ intent: 'app_help', reply: 'Plus button dabayein, phir Scan Food.' });
    const res = await say('Photo se food kaise log karte hain?');
    expect(res.body.reply).toBe('Plus button dabayein, phir Scan Food.');
    expect(geminiClient.generateText).not.toHaveBeenCalled();
  });

  test('a question about the user\'s data still gets the data first', async () => {
    geminiClient.generateJson.mockResolvedValueOnce({
      intent: 'progress-summary',
      dateRange: 'week',
      reply: 'ignored: written without the data',
    });
    geminiClient.generateText.mockResolvedValueOnce('Is hafte kuch log nahi hua.');
    const res = await say('is hafte ka hisaab batao');
    expect(res.body.reply).toBe('Is hafte kuch log nahi hua.');
    expect(geminiClient.generateText).toHaveBeenCalledTimes(1);
  });
});

test('the today reply says how far over the goal it is', () => {
  const summary = {
    mealCount: 2,
    totals: { calories: 2100, protein: 80, carbs: 250, fats: 70 },
    meals: [
      { dishName: 'Nihari', mealType: 'dinner', calories: 900 },
      { dishName: 'Paratha', mealType: 'breakfast', calories: 1200 },
    ],
  };
  expect(todaySummaryReply(summary, { calorieGoal: 1800 }, 'en')).toBe(
    "So far today you've logged 2 items, Paratha (breakfast) and Nihari (dinner), about 2,100 kcal in all " +
      "(protein 80 g, carbs 250 g, fats 70 g). That's about 300 kcal over your 1,800 kcal goal."
  );
});

test('"X ke saath Y" and "X with Y" are two foods', () => {
  expect(quickIntent('ek omelette ke saath 2 puri add karo')).toEqual({
    kind: 'meal',
    items: [
      { name: 'omelette', quantity: 1, unit: null },
      { name: 'puri', quantity: 2, unit: null },
    ],
    mealType: null,
  });
  expect(quickIntent('add 1 omelette with 1 paratha for breakfast').items.map((i) => i.name)).toEqual(['omelette', 'paratha']);
});
