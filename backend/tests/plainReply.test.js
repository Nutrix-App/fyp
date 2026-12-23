const { plainReply } = require('../utils/plainReply');

describe('plainReply: NutriBot replies read like a person wrote them', () => {
  test('drops bold stars and headings', () => {
    expect(plainReply('Aap ke **snack** mein **288 kcal**')).toBe('Aap ke snack mein 288 kcal');
    expect(plainReply('## Today\nAll good')).toBe('Today\nAll good');
  });

  test('turns dash lists into dots and em dashes into commas', () => {
    expect(plainReply('- Roti\n- Daal')).toBe('• Roti\n• Daal');
    expect(plainReply('Weekdays — 1630 kcal, weekends – 1460')).toBe('Weekdays, 1630 kcal, weekends, 1460');
  });

  test('removes quotes around short words but keeps apostrophes', () => {
    expect(plainReply('"haan" ya "nahi" bolein')).toBe('haan ya nahi bolein');
    expect(plainReply("say 'yes' or 'no'")).toBe('say yes or no');
    expect(plainReply("It's Ali's plate")).toBe("It's Ali's plate");
  });

  test('leaves plain text alone', () => {
    expect(plainReply('Ho gaya! 2 pieces Gulab Jamun (288 kcal) snack mein add kar diya.')).toBe(
      'Ho gaya! 2 pieces Gulab Jamun (288 kcal) snack mein add kar diya.'
    );
  });
});
