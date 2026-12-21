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
    partial: doc?.monthlyPlan?.partial
      ? {
          day: doc.monthlyPlan.partial.day,
          sets: doc.monthlyPlan.partial.sets.map((s) => ({ id: s.id, done: s.done })),
        }
      : null,
  },
  workouts: (doc?.workouts ?? []).map((w) => ({
    workoutId: w.workoutId,
    planDay: w.planDay,
    title: w.title,
    minutes: w.minutes,
    kcal: w.kcal,
    exerciseCount: w.exerciseCount,
    setsDone: w.setsDone,
    seconds: w.seconds,
    complete: w.complete,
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
  const { level = null, startedAt = null, completedDays = [], effort = 0, swaps = [], partial = null } = req.body;
  doc.monthlyPlan = {
    level,
    startedAt: startedAt ? new Date(startedAt) : null,
    completedDays: [...new Set(completedDays)],
    effort,
    swaps: swaps.map(({ day, from, to }) => ({ day, from, to })),
    partial: partial ? { day: partial.day, sets: partial.sets.map(({ id, done }) => ({ id, done })) } : null,
  };
  await doc.save();
  res.json(toResponse(doc));
};

// @route POST /api/exercise/workouts
// The same workoutId again replaces that entry (it grows as sets are done).
const addWorkout = async (req, res) => {
  const doc = await findOrCreate(req.user._id);
  const { workoutId, planDay = null, title, minutes, kcal, exerciseCount, completedAt } = req.body;
  const { setsDone = 0, seconds = 0, complete = true } = req.body;
  const entry = {
    workoutId,
    planDay,
    title,
    minutes,
    kcal,
    exerciseCount,
    setsDone,
    seconds,
    complete,
    completedAt: completedAt ? new Date(completedAt) : new Date(),
  };
  const index = doc.workouts.findIndex((w) => w.workoutId === workoutId);
  if (index >= 0) {
    doc.workouts.splice(index, 1, entry);
  } else {
    doc.workouts.push(entry);
    // Keep the newest ones; far more than a year of daily workouts.
    if (doc.workouts.length > MAX_WORKOUTS) doc.workouts.splice(0, doc.workouts.length - MAX_WORKOUTS);
  }
  await doc.save();
  res.status(201).json(toResponse(doc));
};

module.exports = { getProgress, saveMonthlyPlan, addWorkout };
