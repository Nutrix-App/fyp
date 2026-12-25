const data = require('../data/breadPieces.json');
const { piecesFor, isGenericRoti, pickRoti, sizeSaid } = require('../utils/breadPieces');

test('every group: small < medium < large, with a source', () => {
  for (const [name, g] of Object.entries(data.groups)) {
    expect(g.sizes.small).toBeLessThan(g.sizes.medium);
    expect(g.sizes.medium).toBeLessThan(g.sizes.large);
    expect(g.source).toMatch(/USDA/);
    expect(typeof g.word).toBe('string');
    expect(name).toBeTruthy();
  }
  for (const [name, group] of Object.entries(data.foods)) {
    expect(data.groups[group] || data.foodSizes[name]).toBeDefined();
  }
  for (const own of Object.values(data.foodSizes)) {
    expect(own.sizes.small).toBeLessThan(own.sizes.medium);
    expect(own.sizes.medium).toBeLessThan(own.sizes.large);
  }
});

test('roti sizes are the USDA FNDDS ones; naan and paratha follow 0.5x / 1x / 1.5x', () => {
  expect(piecesFor({ dishName: 'Chapati/Roti' })).toEqual({ group: 'roti', word: 'roti', small: 27, medium: 40, large: 52 });
  expect(piecesFor({ dishName: 'Naan' })).toMatchObject({ small: 53, medium: 106, large: 159 });
  expect(piecesFor({ dishName: 'Plain parantha/paratha' })).toMatchObject({ small: 40, medium: 79, large: 119 });
  expect(piecesFor({ dishName: 'Biryani' })).toBeNull();
});

test('only a plain "roti" / "chapati" is asked about', () => {
  for (const n of ['roti', 'Roti', 'rotiyan', 'chapati', 'phulka', 'روٹی']) expect(isGenericRoti(n)).toBe(true);
  for (const n of ['makki ki roti', 'missi roti', 'naan', 'double roti']) expect(isGenericRoti(n)).toBe(false);
});

test('a reply picks one roti, by button text or by a word', () => {
  expect(pickRoti('Gandum ki roti').dishName).toBe('Chapati/Roti');
  expect(pickRoti('atta wali').dishName).toBe('Chapati/Roti');
  expect(pickRoti('makki wali').dishName).toBe('Makki ki roti');
  expect(pickRoti('Missi roti').dishName).toBe('Missi Roti');
  expect(pickRoti('hmm')).toBeNull();
  expect(pickRoti('makki aur missi')).toBeNull(); // two: ask again
});

test('a size is used only when one is said', () => {
  expect(sizeSaid('2 bari roti')).toBe('large');
  expect(sizeSaid('1 chhoti naan')).toBe('small');
  expect(sizeSaid('2 roti')).toBeNull();
});

test('plain paratha and puri: "paratha" / "puri" mean the plain ones, and Poori is counted like a puri', () => {
  const { defaultFor } = require('../utils/whichFood');
  for (const n of ['paratha', 'parathe', 'sada paratha', 'Simple Paratha', 'پراٹھا']) expect(defaultFor(n)).toBe('Plain parantha/paratha');
  for (const n of ['puri', 'poori', 'puris', 'plain puri', 'پوری']) expect(defaultFor(n)).toBe('Poori');
  for (const n of ['dal paratha', 'aloo paratha', 'bhel puri', 'halwa puri']) expect(defaultFor(n)).toBeNull();
  expect(piecesFor({ dishName: 'Poori' })).toMatchObject({ group: 'puri', small: 18, medium: 36, large: 54 });
});
