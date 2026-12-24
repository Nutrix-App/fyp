const data = require('../data/drinkServings.json');
const { servingsFor, gramsForMl } = require('../utils/drinkServings');
const which = require('../utils/whichFood');

test('a cup and a glass are 250 ml (Pakistan Dietary Guidelines); small / large are 0.5x / 1.5x', () => {
  expect(data.sizesMl).toEqual({ small: 125, medium: 250, large: 375 });
  expect(data.about).toMatch(/Pakistan Dietary Guidelines/);
  for (const w of Object.values(data.weights)) expect(w.source).toMatch(/USDA FNDDS/);
  for (const f of Object.values(data.foods)) {
    expect(['cup', 'glass']).toContain(f.container);
    expect(data.weights[f.weight]).toBeDefined();
  }
});

test('grams come from ml with each drink\'s USDA weight', () => {
  expect(servingsFor({ dishName: 'Pakistani Chai (milk tea)' })).toEqual({ container: 'cup', gramsPerMl: 1.0144, small: 127, medium: 254, large: 380 });
  expect(servingsFor({ dishName: 'Sweet Lassi / Meethi Lassi' })).toMatchObject({ container: 'glass', medium: 258 });
  expect(servingsFor({ dishName: 'Orange Juice (fresh)' })).toMatchObject({ container: 'glass', medium: 262 });
  expect(servingsFor({ dishName: 'Naan' })).toBeNull();
  expect(gramsForMl(servingsFor({ dishName: 'Orange Juice (fresh)' }), 250)).toBe(262.1);
});

test('not drinks: coffee biscuit, coffee ice cream, smoothie bowls, espresso shot', () => {
  for (const n of ['Coffee biscuit', 'Coffee ice cream', 'Berry Protein Smoothie Bowl', 'Espreso coffee']) {
    expect(servingsFor({ dishName: n })).toBeNull();
  }
});

test('plain words: chai / doodh / paani have one meaning; juice / lassi / coffee are asked about', () => {
  expect(which.defaultFor('chai')).toBe('Pakistani Chai (milk tea)');
  expect(which.defaultFor('Doodh')).toBe('Plain Milk (full cream)');
  expect(which.defaultFor('paani')).toBe('Mineral / Drinking Water');
  expect(which.defaultFor('green tea')).toBeNull();
  expect(which.whichGroupFor('juice')).toBe('juice');
  expect(which.whichGroupFor('lassi')).toBe('lassi');
  expect(which.whichGroupFor('cold drink')).toBe('cold_drink');
  expect(which.whichGroupFor('coffee')).toBe('coffee');
  expect(which.whichGroupFor('roti')).toBe('roti');
  expect(which.whichGroupFor('mango lassi')).toBeNull();
});

test('a reply picks one kind, by button text or a word; two kinds asks again', () => {
  expect(which.pickOption('juice', 'Mango').dishName).toBe('Mango Juice (fresh)');
  expect(which.pickOption('juice', 'kinnow wala').dishName).toBe('Kinnow Juice (fresh)');
  expect(which.pickOption('lassi', 'namkeen').dishName).toBe('Salted Lassi / Namkeen Lassi');
  expect(which.pickOption('lassi', 'Mango lassi').dishName).toBe('Mango Lassi');
  expect(which.pickOption('coffee', 'doodh wali').dishName).toBe('Doodh Coffee (milk coffee, sweetened)');
  expect(which.pickOption('cold_drink', '7up').dishName).toBe('7UP');
  expect(which.pickOption('roti', 'makki wali').dishName).toBe('Makki ki roti');
  expect(which.pickOption('juice', 'orange ya apple')).toBeNull();
});

test('a roti named by its kind in any spelling is that roti', () => {
  expect(which.defaultFor('bajre ki roti')).toBe('Bajra ki roti');
  expect(which.defaultFor('makai ki roti')).toBe('Makki ki roti');
  expect(which.defaultFor('jawar roti')).toBe('Jowar ki roti');
  expect(which.defaultFor('gandum ki roti')).toBe('Chapati/Roti');
  expect(which.defaultFor('roti')).toBeNull();
  expect(which.defaultFor('double roti')).toBeNull();
});
