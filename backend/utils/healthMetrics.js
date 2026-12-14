// Server-side port of frontend/lib/utils/health_metrics.dart — the same
// BMR / TDEE / calorie-goal / macro-split math the Flutter app already
// uses, needed here so GET /api/insights can derive a user's targets
// from their stored setup stats without the client having to pass them
// in. Keep this in sync with the Dart version: same formulas, same
// constants, same rounding, so both surfaces show identical numbers.

const { effectiveAge } = require('./age');

// BMR -> TDEE activity multipliers. User Setup only surfaces the first
// four; `veryActive` exists for parity with the Dart enum.
const ACTIVITY_FACTORS = {
  sedentary: 1.2,
  light: 1.375,
  moderate: 1.55,
  active: 1.725,
  veryActive: 1.9,
};

// Fallback for profiles created before the Stats step collected an
// activity level (matches Dart's `defaultActivityLevel`).
const DEFAULT_ACTIVITY_LEVEL = 'light';

const MIN_CALORIE_GOAL = 800;
const MAX_CALORIE_GOAL = 6000;

// Max safe daily deficit/surplus — keeps the implied rate of weight
// change within the standard 0.5-1 kg/week guideline.
const MAX_DAILY_ADJUSTMENT_KCAL = 750;

const clamp = (value, min, max) => Math.min(Math.max(value, min), max);

/**
 * Parse a stored `activityLevel` string back into a known key, falling
 * back to {@link DEFAULT_ACTIVITY_LEVEL} for null/unrecognised values.
 */
const activityLevelFromStorage = (value) =>
  Object.prototype.hasOwnProperty.call(ACTIVITY_FACTORS, value) ? value : DEFAULT_ACTIVITY_LEVEL;

/**
 * Mifflin-St Jeor BMR. No standard version exists for a non-binary
 * gender input — this averages the male (+5) and female (-161)
 * constants (-78) as a middle ground, same as the Dart version.
 */
const calculateBmr = ({ heightCm, weightKg, age, gender }) => {
  const base = 10 * weightKg + 6.25 * heightCm - 5 * age;
  if (gender === 'male') return base + 5;
  if (gender === 'female') return base - 161;
  return base - 78;
};

/**
 * How aggressive the deficit/surplus should be, based on how far the
 * target weight is from the current weight — closer = gentler.
 */
const weightGapAdjustmentKcal = (weightGapKg) => {
  if (weightGapKg < 2) return 200;
  if (weightGapKg < 5) return 350;
  if (weightGapKg < 10) return 500;
  return MAX_DAILY_ADJUSTMENT_KCAL;
};

/**
 * BMR * activity factor = TDEE, then adjusted by `goal` and the
 * current-to-target weight gap, clamped to a safe range.
 * `maintain_weight` always gets a zero adjustment.
 */
const calculateCalorieGoal = ({
  heightCm,
  weightKg,
  targetWeightKg,
  age,
  gender,
  goal,
  activityLevel = DEFAULT_ACTIVITY_LEVEL,
}) => {
  const bmr = calculateBmr({ heightCm, weightKg, age, gender });
  const tdee = bmr * (ACTIVITY_FACTORS[activityLevel] ?? ACTIVITY_FACTORS[DEFAULT_ACTIVITY_LEVEL]);
  const adjustmentKcal = weightGapAdjustmentKcal(Math.abs(targetWeightKg - weightKg));

  let adjusted = tdee;
  if (goal === 'lose_weight') adjusted = tdee - adjustmentKcal;
  else if (goal === 'gain_weight') adjusted = tdee + adjustmentKcal;

  return clamp(adjusted, MIN_CALORIE_GOAL, MAX_CALORIE_GOAL);
};

/**
 * Split a calorie goal into daily macro-gram targets using a fixed
 * 50/20/30 carbs/protein/fat calorie split (carbs & protein = 4 kcal/g,
 * fat = 9 kcal/g). Mirrors Dart's `calculateMacroGoals`.
 */
const calculateMacroGoals = (calorieGoal) => ({
  carbsGoalG: Math.round((calorieGoal * 0.5) / 4),
  proteinGoalG: Math.round((calorieGoal * 0.2) / 4),
  fatsGoalG: Math.round((calorieGoal * 0.3) / 9),
});

/**
 * Derive a user's daily targets from their stored setup stats, or
 * `null` when the profile is missing anything the formula needs (so
 * callers can show a "finish your setup" prompt instead of guessed
 * numbers). `targetWeight` is optional — an absent one means "no gap",
 * matching how User Setup behaved before it collected the field.
 *
 * @param {{height:number, weight:number, age:number, gender:string,
 *          goal:string, activityLevel?:string, targetWeight?:number}} user
 * @returns {{calorieGoal:number, carbsGoalG:number, proteinGoalG:number,
 *            fatsGoalG:number} | null}
 */
const goalsForUser = (user) => {
  if (!user) return null;
  const { height, weight, gender, goal } = user;
  const age = effectiveAge(user);
  if (!height || !weight || !age || !gender || !goal) return null;

  // Edit Stats -> Daily Calorie Goal "CUSTOM" wins over the worked-out goal.
  if (user.customCalorieGoal != null) {
    const calorieGoal = Math.round(user.customCalorieGoal);
    return { calorieGoal, ...calculateMacroGoals(calorieGoal) };
  }

  const calorieGoal = Math.round(
    calculateCalorieGoal({
      heightCm: height,
      weightKg: weight,
      targetWeightKg: user.targetWeight || weight,
      age,
      gender,
      goal,
      activityLevel: activityLevelFromStorage(user.activityLevel),
    })
  );

  return { calorieGoal, ...calculateMacroGoals(calorieGoal) };
};

module.exports = {
  ACTIVITY_FACTORS,
  DEFAULT_ACTIVITY_LEVEL,
  MIN_CALORIE_GOAL,
  MAX_CALORIE_GOAL,
  MAX_DAILY_ADJUSTMENT_KCAL,
  activityLevelFromStorage,
  calculateBmr,
  weightGapAdjustmentKcal,
  calculateCalorieGoal,
  calculateMacroGoals,
  goalsForUser,
};
