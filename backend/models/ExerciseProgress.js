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

// Where a half-done plan workout stopped, so it can be continued.
const partialSchema = new mongoose.Schema(
  {
    day: { type: Number, required: true },
    sets: {
      type: [new mongoose.Schema({ id: { type: String, required: true }, done: { type: Number, required: true } }, { _id: false })],
      default: [],
    },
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
    partial: { type: partialSchema, default: null },
  },
  { _id: false }
);

// One workout (history and streak). Saved after every set, so a workout left
// half way still counts.
const workoutSchema = new mongoose.Schema(
  {
    // Made by the app, so a retried save doesn't count twice.
    workoutId: { type: String, required: true },
    planDay: { type: Number, default: null }, // null = practice from the library
    title: { type: String, required: true },
    minutes: { type: Number, required: true },
    kcal: { type: Number, required: true }, // estimate
    exerciseCount: { type: Number, required: true }, // exercises fully done
    setsDone: { type: Number, default: 0 },
    seconds: { type: Number, default: 0 },
    complete: { type: Boolean, default: true }, // false = not all of it
    completedAt: { type: Date, required: true }, // last time something was done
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
