const mongoose = require('mongoose');

// One document per user: the Exercise tab's saved progress. The exercise
// library itself stays in the app (frontend/lib/data/exercise_data.dart);
// this only stores which challenge days / plans the user has, by id.

const challengeSchema = new mongoose.Schema(
  {
    // ChallengePackage.id in exercise_data.dart (e.g. "full_body_blast").
    challengeId: { type: String, required: true },
    startedAt: { type: Date, required: true },
    completedDays: { type: [Number], default: [] }, // 1-based
  },
  { _id: false }
);

const customPlanSchema = new mongoose.Schema(
  {
    // Made by the app when the plan is saved.
    planId: { type: String, required: true },
    title: { type: String, required: true },
    bodyParts: { type: [String], default: [] },
    level: { type: String, enum: ['beginner', 'intermediate', 'advanced'], required: true },
    durationMinutes: { type: Number, required: true },
    // Exercise.id values, in order.
    exerciseIds: { type: [String], default: [] },
    createdAt: { type: Date, required: true },
  },
  { _id: false }
);

const monthlyPlanSchema = new mongoose.Schema(
  {
    // null = follow the app's suggestion (auto).
    level: { type: String, enum: ['light', 'moderate', 'heavy', null], default: null },
    startedAt: { type: Date, default: null },
    completedDays: { type: [Number], default: [] }, // 1-based
  },
  { _id: false }
);

const exerciseProgressSchema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, unique: true },
    challenges: { type: [challengeSchema], default: [] },
    customPlans: { type: [customPlanSchema], default: [] },
    monthlyPlan: { type: monthlyPlanSchema, default: () => ({}) },
  },
  { timestamps: true }
);

module.exports = mongoose.model('ExerciseProgress', exerciseProgressSchema);
