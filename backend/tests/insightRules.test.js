const { buildInsights, MAX_CARDS } = require('../utils/insightRules');

const GOALS = { calorieGoal: 2000, proteinGoalG: 100, carbsGoalG: 250, fatsGoalG: 67 };

const day = (over = {}) => ({ calories: 0, protein: 0, carbs: 0, fats: 0, mealCount: 1, ...over });

// buildInsights with sensible defaults; override per test.
const run = (over = {}) =>
  buildInsights({
    goals: GOALS,
    todayTotals: { calories: 1800, protein: 90, carbs: 220, fats: 60 },
    todayMealCount: 3,
    // Pre-filled with all 3 main meals so the missed-main-meal rule (below)
    // stays quiet by default — its own describe block overrides this.
    todayMealTypes: ['breakfast', 'lunch', 'dinner'],
    weekDays: [],
    nowPktHour: 13,
    ...over,
  });

const ids = (cards) => cards.map((c) => c.id);

describe('buildInsights — guards', () => {
  test('null goals -> a single setup-incomplete prompt', () => {
    const cards = run({ goals: null });
    expect(cards).toHaveLength(1);
    expect(cards[0]).toMatchObject({ id: 'setup-incomplete', type: 'prompt', nutrient: null });
  });

  test('no meals today and none this week -> a single no-data prompt', () => {
    const cards = run({ todayMealCount: 0, weekDays: [] });
    expect(cards).toHaveLength(1);
    expect(cards[0].id).toBe('no-data');
  });

  test('no meals today but data earlier this week -> no-meals-today card, not no-data', () => {
    const cards = run({ todayMealCount: 0, weekDays: [day(), day()] });
    expect(ids(cards)).toContain('no-meals-today');
    expect(ids(cards)).not.toContain('no-data');
  });
});

describe('buildInsights — today rules', () => {
  test('calories over goal (beyond the 5% buffer) -> calories-over warning', () => {
    const cards = run({ todayTotals: { calories: 2300, protein: 90, carbs: 220, fats: 60 } });
    const card = cards.find((c) => c.id === 'calories-over');
    expect(card).toMatchObject({ type: 'warning', nutrient: 'calories' });
    expect(card.message).toContain('300 kcal over');
  });

  test('within 5% of the calorie goal -> no calories-over card', () => {
    const cards = run({ todayTotals: { calories: 2080, protein: 90, carbs: 220, fats: 60 } });
    expect(ids(cards)).not.toContain('calories-over');
  });

  test('protein below 80% of goal -> protein-low suggestion', () => {
    const cards = run({ todayTotals: { calories: 1500, protein: 70, carbs: 180, fats: 50 } });
    expect(cards.find((c) => c.id === 'protein-low')).toMatchObject({
      type: 'suggestion',
      nutrient: 'protein',
    });
  });

  test('protein at/above goal -> protein-goal-met positive, and never protein-low', () => {
    const cards = run({ todayTotals: { calories: 1900, protein: 110, carbs: 220, fats: 60 } });
    expect(ids(cards)).toContain('protein-goal-met');
    expect(ids(cards)).not.toContain('protein-low');
    expect(cards.find((c) => c.id === 'protein-goal-met').type).toBe('positive');
  });

  test('protein between 80% and 100% -> neither low nor met', () => {
    const cards = run({ todayTotals: { calories: 1900, protein: 90, carbs: 220, fats: 60 } });
    expect(ids(cards)).not.toContain('protein-low');
    expect(ids(cards)).not.toContain('protein-goal-met');
  });

  test('carbs >20% over goal -> carbs-high; fats >20% over goal -> fats-high', () => {
    const cards = run({ todayTotals: { calories: 1900, protein: 90, carbs: 320, fats: 90 } });
    expect(ids(cards)).toEqual(expect.arrayContaining(['carbs-high', 'fats-high']));
  });

  test('under-fuelled card only appears in the evening', () => {
    const low = { calories: 900, protein: 90, carbs: 100, fats: 30 };
    expect(ids(run({ todayTotals: low, nowPktHour: 13 }))).not.toContain('calories-low-evening');
    expect(ids(run({ todayTotals: low, nowPktHour: 21 }))).toContain('calories-low-evening');
  });
});

describe('buildInsights — missed main meal', () => {
  test('breakfast not logged yet before its window has passed -> no card', () => {
    const cards = run({ todayMealTypes: ['snack'], nowPktHour: 9 });
    expect(ids(cards)).not.toContain('missed-main-meal');
  });

  test('breakfast still missing after 11am -> missed-main-meal card naming breakfast', () => {
    const cards = run({ todayMealTypes: ['snack'], nowPktHour: 12 });
    const card = cards.find((c) => c.id === 'missed-main-meal');
    expect(card).toMatchObject({ type: 'prompt', nutrient: null });
    expect(card.message).toContain('breakfast');
    expect(card.message).not.toContain('lunch');
  });

  test('breakfast logged -> no card even after 11am', () => {
    const cards = run({ todayMealTypes: ['breakfast'], nowPktHour: 12 });
    expect(ids(cards)).not.toContain('missed-main-meal');
  });

  test('late in the day with only a snack logged -> names all three missed meals', () => {
    const cards = run({ todayMealTypes: ['snack'], nowPktHour: 22 });
    const card = cards.find((c) => c.id === 'missed-main-meal');
    expect(card.message).toContain('breakfast, lunch or dinner');
  });

  test('breakfast + lunch logged, dinner window passed -> names only dinner', () => {
    const cards = run({ todayMealTypes: ['breakfast', 'lunch'], nowPktHour: 22 });
    const card = cards.find((c) => c.id === 'missed-main-meal');
    expect(card.message).toContain('dinner');
    expect(card.message).not.toContain('breakfast');
    expect(card.message).not.toContain('lunch');
  });

  test('a totally empty day (todayMealCount 0) is covered by no-meals-today, not this rule', () => {
    const cards = run({ todayMealCount: 0, todayMealTypes: [], nowPktHour: 22, weekDays: [day()] });
    expect(ids(cards)).toContain('no-meals-today');
    expect(ids(cards)).not.toContain('missed-main-meal');
  });
});

describe('buildInsights — 7-day trends', () => {
  const lowProteinWeek = [
    day({ calories: 1800, protein: 50 }),
    day({ calories: 1800, protein: 55 }),
    day({ calories: 1800, protein: 60 }),
  ];

  test('protein averaging below 80% over >=3 logged days -> protein-trend-low', () => {
    const cards = run({ weekDays: lowProteinWeek });
    expect(cards.find((c) => c.id === 'protein-trend-low')).toMatchObject({ type: 'suggestion' });
  });

  test('the protein trend card supersedes the same-day protein-low card', () => {
    const cards = run({
      todayTotals: { calories: 1500, protein: 40, carbs: 180, fats: 50 },
      weekDays: lowProteinWeek,
    });
    expect(ids(cards)).toContain('protein-trend-low');
    expect(ids(cards)).not.toContain('protein-low');
  });

  test('calories averaging >10% over goal -> calories-trend-over, superseding calories-over', () => {
    const week = [
      day({ calories: 2400, protein: 100 }),
      day({ calories: 2300, protein: 100 }),
      day({ calories: 2500, protein: 100 }),
    ];
    const cards = run({
      todayTotals: { calories: 2600, protein: 100, carbs: 220, fats: 60 },
      weekDays: week,
    });
    expect(ids(cards)).toContain('calories-trend-over');
    expect(ids(cards)).not.toContain('calories-over');
  });

  test('fewer than 3 logged days -> logging-sparse prompt, no trend cards', () => {
    const cards = run({ weekDays: [day({ protein: 10 }), day({ protein: 10 })] });
    expect(ids(cards)).toContain('logging-sparse');
    expect(ids(cards)).not.toContain('protein-trend-low');
  });

  test('3+ logged days -> no logging-sparse card', () => {
    const cards = run({ weekDays: lowProteinWeek });
    expect(ids(cards)).not.toContain('logging-sparse');
  });
});

describe('buildInsights — ordering & size', () => {
  test('cards are ordered warning -> suggestion -> prompt -> positive', () => {
    const cards = run({
      todayMealCount: 3,
      todayTotals: { calories: 2300, protein: 110, carbs: 320, fats: 90 },
    });
    const rank = { warning: 0, suggestion: 1, prompt: 2, positive: 3 };
    const seq = cards.map((c) => rank[c.type]);
    expect(seq).toEqual([...seq].sort((a, b) => a - b));
  });

  test('never returns more than MAX_CARDS', () => {
    const cards = run({
      todayTotals: { calories: 2300, protein: 40, carbs: 320, fats: 90 },
      weekDays: [
        day({ calories: 2400, protein: 40 }),
        day({ calories: 2400, protein: 40 }),
        day({ calories: 2400, protein: 40 }),
        day({ calories: 2400, protein: 40 }),
      ],
    });
    expect(cards.length).toBeLessThanOrEqual(MAX_CARDS);
  });

  test('a well-balanced day still yields at least one (positive) card', () => {
    const cards = run({ todayTotals: { calories: 1950, protein: 105, carbs: 240, fats: 65 } });
    expect(cards.length).toBeGreaterThanOrEqual(1);
    expect(cards.some((c) => c.type === 'positive')).toBe(true);
  });
});
