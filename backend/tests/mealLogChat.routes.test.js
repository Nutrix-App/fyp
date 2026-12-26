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
// What Gemini would understand from the NEXT message. Messages the fast path
// reads itself (services/quickReply.js) never reach Gemini, so a reply queued
// for one of them is dropped here instead of answering the message after it.
const understands = (items, mealType = 'lunch') => {
  geminiClient.generateJson.mockReset();
  geminiClient.generateJson.mockResolvedValueOnce({ intent: 'log_meal', items, mealType });
};

test('offers the meal first and saves it only after "haan"', async () => {
  understands([
    { name: 'lentil soup', quantity: 200, unit: 'g' },
    { name: 'gulab jamun', quantity: 2, unit: null },
  ]);
  const offer = await say('lunch mein 200g lentil soup aur 2 gulab jamun add karo');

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
  understands([{ name: 'lentil soup', quantity: 150, unit: 'g' }]);
  const offer = await say('lunch mein 150g lentil soup add karo');
  const done = await say(offer.body.confirm.yes, offer.body.conversationId);
  expect(done.body.mealsLogged).toBe(true);
  expect(await MealLog.countDocuments()).toBe(1);
});

test('tapping "Nahi" saves nothing', async () => {
  understands([{ name: 'lentil soup', quantity: 150, unit: 'g' }]);
  const offer = await say('lunch mein 150g lentil soup add karo');
  const done = await say(offer.body.confirm.no, offer.body.conversationId);
  expect(done.body.reply).toBe('Theek hai, kuch add nahi kiya.');
  expect(await MealLog.countDocuments()).toBe(0);
});

test('"nahi" saves nothing, and an unclear reply asks again', async () => {
  understands([{ name: 'lentil soup', quantity: 100, unit: 'g' }]);
  const offer = await say('add 100 grams lentil soup');
  const again = await say('hmm', offer.body.conversationId);
  expect(again.body.reply).toContain('Daal');
  // No meal was named, so it asks which one, with a button for each meal.
  const ask = { options: ['Breakfast', 'Lunch', 'Dinner', 'Snack'], no: 'No' };
  expect(offer.body.confirm).toEqual(ask); // asked in English
  expect(again.body.confirm).toEqual(ask); // still waiting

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

test('"chicken biryani" finds the listed "Biryani"', async () => {
  await ManualFood.create(food('Biryani', 'Biryani', { nutrixKey: 'biryani' }));
  understands([{ name: 'chicken biryani', quantity: 1, unit: 'plate' }]);
  const res = await say('1 plate chicken biryani add karo');
  expect(res.body.reply).toContain('1 plate Biryani (392 g');
});

test('"nahi, 3 gulab jamun karo" does not save the old offer; a new one is made', async () => {
  understands([{ name: 'gulab jamun', quantity: 2, unit: null }]);
  const offer = await say('add 2 gulab jamun to lunch');
  // Gemini guesses dinner, but only the amount was changed: the offer's lunch stays.
  understands([{ name: 'gulab jamun', quantity: 3, unit: null }], 'dinner');
  const second = await say('nahi, 3 gulab jamun karo', offer.body.conversationId);

  expect(second.body.reply).toMatch(/^Lunch mein yeh add kar doon\?/);
  expect(second.body.reply).toContain('3 pieces');
  expect(await MealLog.countDocuments()).toBe(0);

  await say('haan', offer.body.conversationId);
  const logs = await MealLog.find().lean();
  expect(logs).toHaveLength(1);
  expect(logs[0]).toMatchObject({ mealType: 'lunch', estimatedGrams: 135 });
});

describe('asks which meal when none is named', () => {
  const MEAL_BUTTONS = { options: ['Breakfast', 'Lunch', 'Dinner', 'Snack'], no: 'Nahi' };

  test('"2 gulab jamun log kar do" asks, with a button for each meal, even if Gemini guesses one', async () => {
    understands([{ name: 'gulab jamun', quantity: 2, unit: null }], 'snack');
    const res = await say('2 gulab jamun log kar do');
    expect(res.body.reply).toMatch(/^Yeh kis meal mein add karoon\?\n• 2 pieces Gulab Jamun/);
    expect(res.body.reply).not.toMatch(/snack/i);
    expect(res.body.confirm).toEqual(MEAL_BUTTONS);
    expect(await MealLog.countDocuments()).toBe(0);
  });

  test.each([
    ['Breakfast', 'breakfast'],
    ['Lunch', 'lunch'],
    ['Dinner', 'dinner'],
    ['Snack', 'snack'],
    ['raat ke khane mein', 'dinner'],
  ])('answering "%s" saves it to %s', async (answer, meal) => {
    understands([{ name: 'gulab jamun', quantity: 2, unit: null }], null);
    const ask = await say('2 gulab jamun log kar do');
    const done = await say(answer, ask.body.conversationId);
    expect(done.body.mealsLogged).toBe(true);
    expect(done.body.confirm).toBeNull();
    expect(done.body.reply).toContain(`aap ke ${meal} mein add kar diya`);
    const logs = await MealLog.find().lean();
    expect(logs).toHaveLength(1);
    expect(logs[0]).toMatchObject({ mealType: meal, confirmedPortion: { unit: 'piece', amount: 2 } });
  });

  test('"Nahi" saves nothing; anything else asks again', async () => {
    understands([{ name: 'gulab jamun', quantity: 2, unit: null }], null);
    const ask = await say('2 gulab jamun log kar do');
    const again = await say('hmm', ask.body.conversationId);
    expect(again.body.reply).toMatch(/^Yeh kis meal mein add karoon\?/);
    expect(again.body.confirm).toEqual(MEAL_BUTTONS);
    const no = await say('Nahi', ask.body.conversationId);
    expect(no.body.reply).toBe('Theek hai, kuch add nahi kiya.');
    expect(await MealLog.countDocuments()).toBe(0);
  });

  test('the meal of an earlier, finished request is not reused', async () => {
    understands([{ name: 'gulab jamun', quantity: 2, unit: null }], 'lunch');
    const first = await say('lunch mein 2 gulab jamun add karo');
    await say('haan', first.body.conversationId);

    understands([{ name: 'gulab jamun', quantity: 1, unit: null }], 'lunch');
    const second = await say('1 gulab jamun add karo', first.body.conversationId);
    expect(second.body.reply).toMatch(/^Yeh kis meal mein add karoon\?/);
  });

  test('English asks in English', async () => {
    understands([{ name: 'gulab jamun', quantity: 2, unit: null }], null);
    const res = await say('please add 2 gulab jamun');
    expect(res.body.reply).toMatch(/^Which meal should I add this to\?/);
    expect(res.body.confirm).toEqual({ ...MEAL_BUTTONS, no: 'No' });
  });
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

describe('asks how much instead of guessing', () => {
  beforeEach(async () => ManualFood.create(food('Biryani', 'Biryani', { nutrixKey: 'biryani' })));

  test('Gemini fills in "1 plate" the user never said: the chat asks, with examples', async () => {
    understands([{ name: 'biryani', quantity: 1, unit: 'plate' }]);
    const res = await say('lunch mein biryani add kar do');
    expect(res.body.reply).toContain('Biryani kitna tha? Jaise 1 plate, aadhi plate, 1 katori, ya grams mein.');
    expect(res.body.confirm).toBeNull(); // no yes/no until the amount is known
    expect(await MealLog.countDocuments()).toBe(0);
  });

  test('the answer to the question makes the offer ("aadhi plate" -> ½ plate)', async () => {
    understands([{ name: 'biryani', quantity: null, unit: null }]);
    const ask = await say('lunch mein biryani add kar do');
    understands([{ name: 'biryani', quantity: 0.5, unit: 'plate' }]);
    const offer = await say('aadhi plate', ask.body.conversationId);
    expect(offer.body.reply).toContain('• ½ plate Biryani (196 g)');
    expect(offer.body.confirm).toEqual({ yes: 'Haan, add karo', no: 'Nahi' });
  });

  test('"gulab jamun add karo" (no number) asks how many pieces', async () => {
    understands([{ name: 'gulab jamun', quantity: 2, unit: null }]);
    const res = await say('gulab jamun add karo');
    expect(res.body.reply).toContain('Gulab Jamun kitne pieces the? Jaise 2 pieces, ya grams mein.');
    expect(await MealLog.countDocuments()).toBe(0);
  });

  test('English gets the question in English', async () => {
    understands([{ name: 'biryani', quantity: 1, unit: 'plate' }]);
    const res = await say('please add biryani to my lunch');
    expect(res.body.reply).toContain('How much Biryani? For example 1 plate, half a plate, 1 katori, or in grams.');
  });

  test('Urdu script: "دو" before the food is 2, "کر دو" at the end is not', async () => {
    understands([{ name: 'gulab jamun', quantity: 2, unit: null }]);
    const two = await say('لنچ میں دو گلاب جامن ایڈ کر دو');
    expect(two.body.reply).toContain('2 pieces Gulab Jamun');

    understands([{ name: 'gulab jamun', quantity: 2, unit: null }]);
    const none = await say('لنچ میں گلاب جامن ایڈ کر دو');
    expect(none.body.reply).toContain('kitne pieces');
  });
});

describe('bread: counted by piece, small / medium / large', () => {
  beforeEach(async () =>
    ManualFood.create([
      food('Chapati/Roti', 'Roti', { calories: 202.31, carbs: 35.65, protein: 5.88, fats: 3.56 }),
      food('Makki ki roti', 'Makki Ki Roti', { calories: 263.97 }),
      food('Missi Roti', 'Missi Roti'),
      food('Soya roti', 'Soya Roti'),
      food('Paushtik roti', 'Paushtik Roti'),
      food('Naan', 'Naan', { calories: 286.45 }),
    ])
  );

  test('"1 roti" asks which roti, with a button for each', async () => {
    understands([{ name: 'roti', quantity: 1, unit: null }], 'lunch');
    const res = await say('lunch mein 1 roti add karo');
    expect(res.body.reply).toBe('Kaun si roti thi?');
    expect(res.body.confirm).toEqual({
      options: [
        'Gandum ki roti',
        'Makki ki roti',
        'Bajra ki roti',
        'Jowar ki roti',
        'Tandoori roti',
        'Rumali roti',
        'Missi roti',
        'Soya roti',
        'Paushtik roti',
      ],
      no: 'Nahi',
    });
    expect(await MealLog.countDocuments()).toBe(0);
  });

  test('picking "Gandum ki roti" offers 1 medium roti (40 g), then "haan" saves it', async () => {
    understands([{ name: 'roti', quantity: 1, unit: null }], 'lunch');
    const ask = await say('lunch mein 1 roti add karo');
    const offer = await say('Gandum ki roti', ask.body.conversationId);
    expect(offer.body.reply).toMatch(/^Lunch mein yeh add kar doon\?\n• 1 medium Roti \(40 g\), 81 kcal/);
    expect(offer.body.confirm).toEqual({ yes: 'Haan, add karo', no: 'Nahi' });

    const done = await say('haan', ask.body.conversationId);
    expect(done.body.mealsLogged).toBe(true);
    const [log] = await MealLog.find().lean();
    expect(log).toMatchObject({
      dishName: 'Chapati/Roti',
      estimatedGrams: 40,
      calories: 80.9,
      mealType: 'lunch',
      portionType: 'pieces',
      confirmedPortion: { unit: 'piece', amount: 1, grams: 40, size: 'medium' },
    });
  });

  test('typing "makki wali" picks makki ki roti; sizes and counts multiply', async () => {
    understands([{ name: 'roti', quantity: 2, unit: null }], 'dinner');
    const ask = await say('dinner mein 2 bari roti add karo');
    const offer = await say('makki wali', ask.body.conversationId);
    expect(offer.body.reply).toContain('• 2 large Makki Ki Roti (150 g)');
  });

  test('"makki ki roti" by name is not asked again', async () => {
    understands([{ name: 'makki ki roti', quantity: 1, unit: null }], 'lunch');
    const res = await say('lunch mein 1 makki ki roti add karo');
    expect(res.body.reply).toContain('• 1 medium Makki Ki Roti (60 g)');
  });

  test('"roti add karo" with no number asks how many first, with sizes', async () => {
    understands([{ name: 'roti', quantity: null, unit: null }], 'lunch');
    const res = await say('lunch mein roti add karo');
    expect(res.body.reply).toContain('Roti kitni thin? Jaise 2 roti, small, medium ya large, ya grams mein.');
  });

  test('a naan is counted too: "1 chhoti naan" is 53 g', async () => {
    understands([{ name: 'naan', quantity: 1, unit: null }], 'dinner');
    const res = await say('dinner mein 1 chhoti naan add karo');
    expect(res.body.reply).toContain('• 1 small Naan (53 g)');
  });

  test('"bajre wali" picks bajra ki roti, with its own sizes from the roti CSV (1 medium = 55 g)', async () => {
    await ManualFood.create(food('Bajra ki roti', 'Bajra Ki Roti', { calories: 252 }));
    understands([{ name: 'roti', quantity: 1, unit: null }], 'dinner');
    const ask = await say('dinner mein 1 roti add karo');
    const offer = await say('bajre wali', ask.body.conversationId);
    expect(offer.body.reply).toContain('• 1 medium Bajra Ki Roti (55 g), 139 kcal');
  });

  test('"Nahi" to "which roti?" adds nothing', async () => {
    understands([{ name: 'roti', quantity: 1, unit: null }], 'lunch');
    const ask = await say('lunch mein 1 roti add karo');
    const no = await say('Nahi', ask.body.conversationId);
    expect(no.body.reply).toBe('Theek hai, kuch add nahi kiya.');
    expect(no.body.confirm).toBeNull();
  });
});

describe('drinks: by cup or glass (250 ml), small / medium / large, or ml', () => {
  beforeEach(async () =>
    ManualFood.create([
      food('Pakistani Chai (milk tea)', 'Pakistani Chai', { calories: 42 }),
      food('Sweet Lassi / Meethi Lassi', 'Meethi Lassi', { calories: 65 }),
      food('Salted Lassi / Namkeen Lassi', 'Salted Lassi / Namkeen Lassi', { calories: 36.5 }),
      food('Plain Lassi (unsweetened)', 'Plain Lassi', { calories: 36.6 }),
      food('Mango Lassi', 'Mango Lassi', { calories: 76.6 }),
      food('Orange Juice (fresh)', 'Orange Juice', { calories: 45 }),
      food('Kinnow Juice (fresh)', 'Kinnow Juice', { calories: 47 }),
      food('Mango Juice (fresh)', 'Mango Juice', { calories: 63.5 }),
      food('Apple Juice (unsweetened)', 'Apple Juice', { calories: 46 }),
      food('Pomegranate Juice (fresh)', 'Pomegranate Juice', { calories: 54 }),
      food('Mixed Fruit Juice', 'Mixed Fruit Juice', { calories: 48 }),
      food('Plain Milk (full cream)', 'Plain Milk (Full Cream)', { calories: 64 }),
      food('Mineral / Drinking Water', 'Mineral / Drinking Water', { calories: 0, carbs: 0, protein: 0, fats: 0 }),
    ])
  );

  test('"1 glass lassi" asks which lassi; "Meethi lassi" offers 1 glass (258 g), "haan" saves it', async () => {
    understands([{ name: 'lassi', quantity: 1, unit: 'glass' }], 'lunch');
    const ask = await say('lunch mein 1 glass lassi add karo');
    expect(ask.body.reply).toBe('Kaun si lassi thi?');
    expect(ask.body.confirm).toEqual({
      options: ['Meethi lassi', 'Namkeen lassi', 'Saadi lassi', 'Mango lassi'],
      no: 'Nahi',
    });

    const offer = await say('Meethi lassi', ask.body.conversationId);
    expect(offer.body.reply).toMatch(/^Lunch mein yeh add kar doon\?\n• 1 glass Meethi Lassi \(258 g\), 168 kcal/);

    const done = await say('haan', ask.body.conversationId);
    expect(done.body.mealsLogged).toBe(true);
    const [log] = await MealLog.find().lean();
    expect(log).toMatchObject({
      dishName: 'Sweet Lassi / Meethi Lassi',
      estimatedGrams: 258,
      calories: 167.7,
      portionType: 'drink',
      confirmedPortion: { unit: 'glass', amount: 1, grams: 258, size: 'medium' },
    });
  });

  test('plain "chai" is doodh wali chai: "2 cup chai" is 2 cups (508 g), no question', async () => {
    understands([{ name: 'chai', quantity: 2, unit: 'cup' }], 'breakfast');
    const res = await say('nashte mein 2 cup chai add karo');
    expect(res.body.reply).toContain('• 2 cups Pakistani Chai (508 g), 213 kcal');
  });

  test('"1 bara glass juice": which juice, then a large glass (375 ml)', async () => {
    understands([{ name: 'juice', quantity: 1, unit: 'glass' }], 'lunch');
    const ask = await say('lunch mein 1 bara glass juice add karo');
    expect(ask.body.reply).toBe('Kaun sa juice tha?');
    expect(ask.body.confirm.options).toEqual(['Orange', 'Kinnow', 'Mango', 'Apple', 'Anar', 'Mixed fruit']);
    const offer = await say('Mango', ask.body.conversationId);
    expect(offer.body.reply).toContain('• 1 large glass Mango Juice (393 g)');
  });

  test('ml works: "250 ml orange juice" is 262.1 g', async () => {
    understands([{ name: 'orange juice', quantity: 250, unit: 'ml' }], 'lunch');
    const res = await say('lunch mein 250 ml orange juice add karo');
    expect(res.body.reply).toContain('• 250 ml Orange Juice (262.1 g)');
  });

  test('"ek glass doodh" is plain milk; "1 liter paani" is 1000 ml of water', async () => {
    understands([{ name: 'doodh', quantity: 1, unit: 'glass' }], 'dinner');
    const milk = await say('dinner mein ek glass doodh add karo');
    expect(milk.body.reply).toContain('• 1 glass Plain Milk (Full Cream) (258 g)');

    understands([{ name: 'paani', quantity: 1000, unit: 'ml' }], 'lunch');
    const water = await say('lunch mein 1 liter paani add karo');
    expect(water.body.reply).toContain('• 1000 ml Mineral / Drinking Water (1014.4 g), 0 kcal');
  });

  test('no amount: asks by glass with sizes, in the user\'s own word, never grams only', async () => {
    understands([{ name: 'lassi', quantity: null, unit: null }], 'lunch');
    const res = await say('lunch mein lassi add karo');
    expect(res.body.reply).toContain('Lassi kitna tha? Jaise 1 glass, chhota ya bara glass, ya ml mein.');
    expect(res.body.reply).not.toContain('Meethi');
  });

  test('"Nahi" to "which juice?" adds nothing', async () => {
    understands([{ name: 'juice', quantity: 1, unit: 'glass' }], 'lunch');
    const ask = await say('lunch mein 1 glass juice add karo');
    const no = await say('Nahi', ask.body.conversationId);
    expect(no.body.reply).toBe('Theek hai, kuch add nahi kiya.');
    expect(await MealLog.countDocuments()).toBe(0);
  });
});

describe('paratha and puri: the plain one, and changing a food on offer', () => {
  beforeEach(async () =>
    ManualFood.create([
      food('Plain parantha/paratha', 'Plain Paratha', { calories: 298.3 }),
      food('Dal parantha/paratha', 'Dal Paratha', { calories: 250 }),
      food('Poori', 'Poori', { calories: 366 }),
      food('Bhel puri', 'Bhel Puri'),
      food('Plain omelette/omlet', 'Omelette', { nutrixKey: 'omelette' }),
    ])
  );

  const logged = async () => (await MealLog.find().sort({ dishName: 1 }).lean()).map((l) => l.dishName);

  test('"omelette ke saath ek paratha" offers the plain paratha, read without Gemini', async () => {
    const res = await say('breakfast mein ek omelette ke saath ek paratha add kar do');
    expect(res.body.reply).toContain('Omelette');
    expect(res.body.reply).toContain('Plain Paratha (79 g)');
    expect(res.body.reply).not.toContain('Dal Paratha');
    expect(geminiClient.generateJson).not.toHaveBeenCalled();
  });

  test('"2 puri" is 2 plain poori (36 g each), not bhel puri', async () => {
    const res = await say('breakfast mein 2 puri add karo');
    expect(res.body.reply).toContain('Poori (72 g)');
    expect(res.body.reply).not.toContain('Bhel');
  });

  test('"simple paratha, dal paratha nahi" swaps it and keeps the omelette, then "haan" saves', async () => {
    const offer = await say('breakfast mein ek omelette aur ek dal paratha add karo');
    expect(offer.body.reply).toContain('Dal Paratha');
    const fixed = await say('simple paratha, dal paratha nahi', offer.body.conversationId);
    expect(fixed.body.reply).toMatch(/^Breakfast mein yeh add kar doon\?/);
    expect(fixed.body.reply).toContain('Plain Paratha (79 g)');
    expect(fixed.body.reply).toContain('Omelette');
    expect(fixed.body.reply).not.toContain('Dal Paratha');
    expect(fixed.body.confirm).toEqual({ yes: 'Haan, add karo', no: 'Nahi' });
    expect(await MealLog.countDocuments()).toBe(0);

    await say('haan', offer.body.conversationId);
    expect(await logged()).toEqual(['Plain omelette/omlet', 'Plain parantha/paratha']);
    expect(geminiClient.generateJson).not.toHaveBeenCalled();
  });

  test('the user\'s own words: "paratha add karna hai, simple paratha, dal paratha nahi" saves the plain one', async () => {
    const offer = await say('breakfast mein ek omelette aur ek dal paratha add karo');
    const done = await say('bhai paratha add karna hai, simple paratha, dal paratha nahi', offer.body.conversationId);
    expect(done.body.mealsLogged).toBe(true);
    expect(done.body.reply).toMatch(/^Ho gaya! /);
    expect(await logged()).toEqual(['Plain omelette/omlet', 'Plain parantha/paratha']);
  });

  test('"paratha ki jagah puri add kar do" saves omelette + 1 poori, not "kuch add nahi kiya"', async () => {
    const offer = await say('breakfast mein ek omelette aur ek paratha add karo');
    const done = await say('paratha ki jagah puri add kar do', offer.body.conversationId);
    expect(done.body.reply).not.toContain('kuch add nahi kiya');
    expect(done.body.mealsLogged).toBe(true);
    expect(await logged()).toEqual(['Plain omelette/omlet', 'Poori']);
    const poori = await MealLog.findOne({ dishName: 'Poori' }).lean();
    expect(poori).toMatchObject({ estimatedGrams: 36, confirmedPortion: { unit: 'piece', amount: 1 } });
  });

  test('"paratha ki jagah 2 puri" (no add word) shows the new offer first', async () => {
    const offer = await say('breakfast mein ek omelette aur ek paratha add karo');
    const fixed = await say('nahi, paratha ki jagah 2 puri', offer.body.conversationId);
    expect(fixed.body.reply).toContain('Poori (72 g)');
    expect(fixed.body.reply).not.toContain('Paratha');
    expect(await MealLog.countDocuments()).toBe(0);
  });

  test('a swap with no meal named yet still asks which meal', async () => {
    const offer = await say('ek omelette aur ek paratha add karo');
    expect(offer.body.confirm.options).toBeDefined();
    const fixed = await say('paratha ki jagah puri', offer.body.conversationId);
    expect(fixed.body.reply).toMatch(/^Yeh kis meal mein add karoon\?/);
    expect(fixed.body.reply).toContain('Poori');
    const done = await say('Breakfast', offer.body.conversationId);
    expect(done.body.mealsLogged).toBe(true);
    expect(await logged()).toEqual(['Plain omelette/omlet', 'Poori']);
  });

  test('"puri instead of paratha" works in English too', async () => {
    const offer = await say('add 1 omelette and 1 paratha to breakfast');
    const fixed = await say('puri instead of paratha', offer.body.conversationId);
    expect(fixed.body.reply).toContain('Poori');
    expect(fixed.body.reply).not.toContain('Paratha');
  });

  test('"haan aur 2 gulab jamun bhi" adds the gulab jamun too, not just the paratha', async () => {
    const offer = await say('breakfast mein ek paratha add karo');
    understands(
      [
        { name: 'paratha', quantity: 1, unit: null },
        { name: 'gulab jamun', quantity: 2, unit: null },
      ],
      'breakfast'
    );
    const next = await say('haan aur 2 gulab jamun bhi', offer.body.conversationId);
    expect(next.body.reply).toContain('Gulab Jamun');
    expect(next.body.reply).toContain('Plain Paratha');
    // "haan" said yes, so both are saved at once.
    expect(next.body.mealsLogged).toBe(true);
    expect(await MealLog.countDocuments()).toBe(2);
  });
});

describe('daal: "which daal?" with a button for each, by katori (240 g)', () => {
  beforeEach(async () =>
    ManualFood.create([
      food('Whole masoor (Masoor ki dal)', 'Masoor Ki Dal', { calories: 54.05 }),
      food('Washed moong dal (Dhuli moong ki dal)', 'Dhuli Moong Ki Dal', { calories: 50 }),
      food('Split bengal gram dal (Channa dal)', 'Chana Dal', { calories: 99.67 }),
      food('Daal Mash', 'Daal Mash', { nutrixKey: 'daal_mash' }),
      food('Mixed dal', 'Mix Dal', { calories: 61.93 }),
      food('Savory Seasoned Lentils', 'Daal', { calories: 114 }),
      food('Chapati/Roti', 'Roti', { calories: 202.31 }),
    ])
  );

  test('"1 katori daal" asks which daal, then offers 240 g of it', async () => {
    const ask = await say('dinner mein 1 katori daal add karo');
    expect(ask.body.reply).toBe('Kaun si daal thi?');
    expect(ask.body.confirm.options).toEqual(['Masoor ki daal', 'Moong ki daal', 'Chana daal', 'Daal mash', 'Mix daal']);
    const offer = await say('Moong ki daal', ask.body.conversationId);
    expect(offer.body.reply).toContain('Dhuli Moong Ki Dal (240 g), 120 kcal');
    expect(offer.body.reply).not.toContain('Savory');
    await say('haan', ask.body.conversationId);
    const [log] = await MealLog.find().lean();
    expect(log).toMatchObject({
      dishName: 'Washed moong dal (Dhuli moong ki dal)',
      estimatedGrams: 240,
      portionType: 'katori',
      confirmedPortion: { unit: 'katori', amount: 1, grams: 240 },
    });
  });

  test('typing the kind works too ("chane ki"), and daal mash uses its own katori', async () => {
    let ask = await say('lunch mein aadhi katori daal add karo');
    let offer = await say('chane ki', ask.body.conversationId);
    expect(offer.body.reply).toContain('Chana Dal (120 g)');
    await say('nahi', ask.body.conversationId);

    ask = await say('lunch mein 1 katori daal add karo');
    offer = await say('Daal mash', ask.body.conversationId);
    expect(offer.body.reply).toContain('Daal Mash (240 g), 653 kcal');
  });

  test('no amount: asks which daal is it and how much, by katori', async () => {
    const res = await say('dinner mein daal add karo');
    expect(res.body.reply).toContain('Daal kitni thi? Jaise 1 katori, aadhi katori, ya grams mein.');
  });

  test('"2 roti aur 1 katori daal" asks which roti, then which daal, then offers both', async () => {
    const ask = await say('dinner mein 2 roti aur 1 katori daal add karo');
    expect(ask.body.reply).toBe('Kaun si roti thi?');
    const next = await say('Gandum ki roti', ask.body.conversationId);
    expect(next.body.reply).toBe('Kaun si daal thi?');
    const offer = await say('Masoor ki daal', ask.body.conversationId);
    expect(offer.body.reply).toContain('2 medium Roti');
    expect(offer.body.reply).toContain('Masoor Ki Dal (240 g)');
  });
});
