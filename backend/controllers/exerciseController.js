const ExerciseProgress = require('../models/ExerciseProgress');

const { MAX_WORKOUTS } = ExerciseProgress;

// Exercise-tab progress (the 30-day plan and finished workouts), saved per
// user. Every write returns the whole progress, so the app can take the
// server's copy as the truth.

const toResponse = (doc) => ({
  monthlyPlan: {
    level: doc?.monthlyPlan?.level ?? null,
    startedAt: doc?.monthlyPlan?.startedAt ?? null,
    completedDays: [...(doc?.monthlyPlan?.completedDays ?? [])].sort((a, b) => a - b),
    effort: doc?.monthlyPlan?.effort ?? 0,
    swaps: (doc?.monthlyPlan?.swaps ?? []).map((s) => ({ day: s.day, from: s.from, to: s.to })),
  },
  workouts: (doc?.workouts ?? []).map((w) => ({
    workoutId: w.workoutId,
    planDay: w.planDay,
    title: w.title,
    minutes: w.minutes,
    kcal: w.kcal,
    exerciseCount: w.exerciseCount,
    completedAt: w.completedAt,
  })),
});

// The user's document, created on first write.
const findOrCreate = async (userId) =>
  (await ExerciseProgress.findOne({ userId })) ?? new ExerciseProgress({ userId });

// @route GET /api/exercise/progress
const getProgress = async (req, res) => {
  const doc = await ExerciseProgress.findOne({ userId: req.user._id });
  res.json(toResponse(doc));
};

// @route PUT /api/exercise/monthly-plan
// Replaces the whole monthly plan — changing level or restarting resets the
// days, swaps and effort anyway.
const saveMonthlyPlan = async (req, res) => {
  const doc = await findOrCreate(req.user._id);
  const { level = null, startedAt = null, completedDays = [], effort = 0, swaps = [] } = req.body;
  doc.monthlyPlan = {
    level,
    startedAt: startedAt ? new Date(startedAt) : null,
    completedDays: [...new Set(completedDays)],
    effort,
    swaps: swaps.map(({ day, from, to }) => ({ day, from, to })),
  };
  await doc.save();
  res.json(toResponse(doc));
};

// @route POST /api/exercise/workouts
const addWorkout = async (req, res) => {
  const doc = await findOrCreate(req.user._id);
  const { workoutId, planDay = null, title, minutes, kcal, exerciseCount, completedAt } = req.body;
  if (!doc.workouts.some((w) => w.workoutId === workoutId)) {
    doc.workouts.push({
      workoutId,
      planDay,
      title,
      minutes,
      kcal,
      exerciseCount,
      completedAt: completedAt ? new Date(completedAt) : new Date(),
    });
    // Keep the newest ones; far more than a year of daily workouts.
    if (doc.workouts.length > MAX_WORKOUTS) doc.workouts.splice(0, doc.workouts.length - MAX_WORKOUTS);
  }
  await doc.save();
  res.status(201).json(toResponse(doc));
};

module.exports = { getProgress, saveMonthlyPlan, addWorkout };
