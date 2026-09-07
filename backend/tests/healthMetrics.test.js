// Mirrors frontend/test/health_metrics_test.dart — the two ports must
// produce identical numbers, so the expected values here are copied from
// the Dart suite.
const {
  activityLevelFromStorage,
  calculateBmr,
  calculateCalorieGoal,
  calculateMacroGoals,
  goalsForUser,
  DEFAULT_ACTIVITY_LEVEL,
  MIN_CALORIE_GOAL,
  MAX_CALORIE_GOAL,
  MAX_DAILY_ADJUSTMENT_KCAL,
} = require('../utils/healthMetrics');

describe('activityLevelFromStorage', () => {
  test('parses each valid stored value', () => {
    for (const level of ['sedentary', 'light', 'moderate', 'active', 'veryActive']) {
      expect(activityLevelFromStorage(level)).toBe(level);
    }
  });

  test('falls back to the default for null/unknown values', () => {
    expect(activityLevelFromStorage(null)).toBe(DEFAULT_ACTIVITY_LEVEL);
    expect(activityLevelFromStorage('not-a-level')).toBe(DEFAULT_ACTIVITY_LEVEL);
  });
});

describe('calculateBmr (Mifflin-St Jeor)', () => {
  test('male: 70kg, 175cm, 25yo -> 1673.75', () => {
    expect(calculateBmr({ heightCm: 175, weightKg: 70, age: 25, gender: 'male' })).toBeCloseTo(
      1673.75,
      2
    );
  });

  test('female: 60kg, 165cm, 30yo -> 1320.25', () => {
    expect(calculateBmr({ heightCm: 165, weightKg: 60, age: 30, gender: 'female' })).toBeCloseTo(
      1320.25,
      2
    );
  });

  test('other gender averages the male/female constants', () => {
    const args = { heightCm: 170, weightKg: 65, age: 28 };
    const male = calculateBmr({ ...args, gender: 'male' });
    const female = calculateBmr({ ...args, gender: 'female' });
    expect(calculateBmr({ ...args, gender: 'other' })).toBeCloseTo((male + female) / 2, 2);
  });
});

describe('calculateCalorieGoal', () => {
  // BMR (male, 70kg, 175cm, 25yo) = 1673.75; TDEE x1.375 (light default).
  const tdee = 1673.75 * 1.375;
  const base = {
    heightCm: 175,
    weightKg: 70,
    age: 25,
    gender: 'male',
  };

  test('maintain_weight applies no adjustment regardless of gap', () => {
    expect(
      calculateCalorieGoal({ ...base, targetWeightKg: 71, goal: 'maintain_weight' })
    ).toBeCloseTo(tdee, 2);
    expect(
      calculateCalorieGoal({ ...base, targetWeightKg: 90, goal: 'maintain_weight' })
    ).toBeCloseTo(tdee, 2);
  });

  test.each([
    [69, 200],
    [66, 350],
    [63, 500],
    [55, 750],
  ])('lose_weight: target %dkg -> tdee - %d', (targetWeightKg, adj) => {
    expect(calculateCalorieGoal({ ...base, targetWeightKg, goal: 'lose_weight' })).toBeCloseTo(
      tdee - adj,
      2
    );
  });

  test('gain_weight mirrors the same tiers as a surplus', () => {
    expect(
      calculateCalorieGoal({ ...base, targetWeightKg: 85, goal: 'gain_weight' })
    ).toBeCloseTo(tdee + MAX_DAILY_ADJUSTMENT_KCAL, 2);
  });

  test('deficit never exceeds the 750 kcal/day cap', () => {
    expect(
      calculateCalorieGoal({ ...base, targetWeightKg: 40, goal: 'lose_weight' })
    ).toBeCloseTo(tdee - MAX_DAILY_ADJUSTMENT_KCAL, 2);
  });

  test('clamps extreme inputs to the 800-6000 range', () => {
    expect(
      calculateCalorieGoal({
        heightCm: 50,
        weightKg: 20,
        targetWeightKg: 20,
        age: 120,
        gender: 'female',
        goal: 'lose_weight',
      })
    ).toBe(MIN_CALORIE_GOAL);
    expect(
      calculateCalorieGoal({
        heightCm: 250,
        weightKg: 300,
        targetWeightKg: 300,
        age: 18,
        gender: 'male',
        goal: 'gain_weight',
      })
    ).toBe(MAX_CALORIE_GOAL);
  });

  test('higher activity level -> higher goal, all else equal', () => {
    const goals = ['sedentary', 'light', 'moderate', 'active', 'veryActive'].map((activityLevel) =>
      calculateCalorieGoal({ ...base, targetWeightKg: 70, goal: 'maintain_weight', activityLevel })
    );
    for (let i = 1; i < goals.length; i += 1) {
      expect(goals[i]).toBeGreaterThan(goals[i - 1]);
    }
  });
});

describe('calculateMacroGoals', () => {
  test('2000 kcal -> 250 / 100 / 67 (50/20/30 split)', () => {
    expect(calculateMacroGoals(2000)).toEqual({
      carbsGoalG: 250,
      proteinGoalG: 100,
      fatsGoalG: 67,
    });
  });

  test('1500 kcal scales proportionally', () => {
    expect(calculateMacroGoals(1500)).toEqual({
      carbsGoalG: 188,
      proteinGoalG: 75,
      fatsGoalG: 50,
    });
  });

  test('implied calories roughly reconstruct the goal', () => {
    for (const calorieGoal of [800, 1200, 1800, 2000, 2500, 3200, 6000]) {
      const g = calculateMacroGoals(calorieGoal);
      const implied = g.carbsGoalG * 4 + g.proteinGoalG * 4 + g.fatsGoalG * 9;
      expect(Math.abs(implied - calorieGoal)).toBeLessThanOrEqual(5);
    }
  });
});

describe('goalsForUser', () => {
  const completeUser = {
    height: 175,
    weight: 70,
    age: 25,
    gender: 'male',
    goal: 'maintain_weight',
    activityLevel: 'light',
    targetWeight: 70,
  };

  test('returns rounded calorie + macro goals for a complete profile', () => {
    const goals = goalsForUser(completeUser);
    expect(goals.calorieGoal).toBe(Math.round(1673.75 * 1.375)); // 2301
    expect(goals).toMatchObject(calculateMacroGoals(goals.calorieGoal));
  });

  test('missing targetWeight is treated as no gap (falls back to current weight)', () => {
    const { targetWeight, ...noTarget } = completeUser;
    expect(goalsForUser(noTarget)).toEqual(goalsForUser({ ...completeUser, targetWeight: 70 }));
  });

  test.each(['height', 'weight', 'age', 'gender', 'goal'])(
    'returns null when %s is missing',
    (field) => {
      const user = { ...completeUser, [field]: null };
      expect(goalsForUser(user)).toBeNull();
    }
  );

  test('returns null for a null user', () => {
    expect(goalsForUser(null)).toBeNull();
  });

  test('unknown stored activityLevel falls back to light, still returns goals', () => {
    const goals = goalsForUser({ ...completeUser, activityLevel: 'legacy-value' });
    expect(goals.calorieGoal).toBe(goalsForUser({ ...completeUser, activityLevel: 'light' }).calorieGoal);
  });
});
