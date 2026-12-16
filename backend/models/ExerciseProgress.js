const mongoose = require('mongoose');

// One document per user: the Exercise tab's saved progress. The exercise
// library and the 30-day plan are built by the app
// (frontend/lib/data/exercise_data.dart, utils/monthly_plan.dart); this
// stores the user's progress in the plan, their changes to it and the
// workouts they finished.

const swapSchema = new mongoose.Schema(
  {
    day: { type: Number, required: true }, // 1-based plan day
    from: { type: String, required: true }, // Exercise.id the plan picked
    to: { type: String, required: true }, // Exercise.id chosen instead
  },
  { _id: false }
);

const monthlyPlanSchema = new mongoose.Schema(
  {
    // null = follow the app's suggestion (auto).
    level: { type: String, enum: ['light', 'moderate', 'heavy', null], default: null },
    startedAt: { type: Date, default: null },
    completedDays: { type: [Number], default: [] }, // 1-based
    // From "Too easy" / "Too hard" after a workout: exercises added to or
    // taken from each day.
    effort: { type: Number, default: 0, min: -2, max: 2 },
    swaps: { type: [swapSchema], default: [] },
  },
  { _id: false }
);

// One finished workout (history and streak).
const workoutSchema = new mongoose.Schema(
  {
    // Made by the app, so a retried save doesn't count twice.
    workoutId: { type: String, required: true },
    planDay: { type: Number, default: null }, // null = practice from the library
    title: { type: String, required: true },
    minutes: { type: Number, required: true },
    kcal: { type: Number, required: true }, // estimate
    exerciseCount: { type: Number, required: true },
    completedAt: { type: Date, required: true },
  },
  { _id: false }
);

const MAX_WORKOUTS = 500;

const exerciseProgressSchema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, unique: true },
    monthlyPlan: { type: monthlyPlanSchema, default: () => ({}) },
    workouts: { type: [workoutSchema], default: [] }, // oldest first
  },
  { timestamps: true }
);

module.exports = mongoose.model('ExerciseProgress', exerciseProgressSchema);
module.exports.MAX_WORKOUTS = MAX_WORKOUTS;
