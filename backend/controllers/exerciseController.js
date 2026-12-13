const ExerciseProgress = require('../models/ExerciseProgress');

// Exercise-tab progress (challenges, custom plans, 30-day monthly plan),
// saved per user. Every write returns the whole progress, so the app can
// take the server's copy as the truth.

const toResponse = (doc) => ({
  challenges: (doc?.challenges ?? []).map((c) => ({
    challengeId: c.challengeId,
    startedAt: c.startedAt,
    completedDays: [...c.completedDays].sort((a, b) => a - b),
  })),
  customPlans: (doc?.customPlans ?? []).map((p) => ({
    planId: p.planId,
    title: p.title,
    bodyParts: p.bodyParts,
    level: p.level,
    durationMinutes: p.durationMinutes,
    exerciseIds: p.exerciseIds,
    createdAt: p.createdAt,
  })),
  monthlyPlan: {
    level: doc?.monthlyPlan?.level ?? null,
    startedAt: doc?.monthlyPlan?.startedAt ?? null,
    completedDays: [...(doc?.monthlyPlan?.completedDays ?? [])].sort((a, b) => a - b),
  },
});

// The user's document, created on first write.
const findOrCreate = async (userId) =>
  (await ExerciseProgress.findOne({ userId })) ?? new ExerciseProgress({ userId });

// @route GET /api/exercise/progress
const getProgress = async (req, res) => {
  const doc = await ExerciseProgress.findOne({ userId: req.user._id });
  res.json(toResponse(doc));
};

// @route POST /api/exercise/challenges/:challengeId/start
// Starting twice keeps the first start date and the progress.
const startChallenge = async (req, res) => {
  const doc = await findOrCreate(req.user._id);
  const { challengeId } = req.params;
  if (!doc.challenges.some((c) => c.challengeId === challengeId)) {
    doc.challenges.push({ challengeId, startedAt: new Date(), completedDays: [] });
  }
  await doc.save();
  res.json(toResponse(doc));
};

// @route POST /api/exercise/challenges/:challengeId/days/:day
// Marks a day done (starts the challenge too, if needed).
const completeChallengeDay = async (req, res) => {
  const doc = await findOrCreate(req.user._id);
  const { challengeId } = req.params;
  const day = Number(req.params.day);
  let challenge = doc.challenges.find((c) => c.challengeId === challengeId);
  if (!challenge) {
    doc.challenges.push({ challengeId, startedAt: new Date(), completedDays: [] });
    challenge = doc.challenges[doc.challenges.length - 1];
  }
  if (!challenge.completedDays.includes(day)) challenge.completedDays.push(day);
  await doc.save();
  res.json(toResponse(doc));
};

// @route POST /api/exercise/custom-plans
// Saving a plan with an existing planId replaces it.
const saveCustomPlan = async (req, res) => {
  const doc = await findOrCreate(req.user._id);
  const { planId, title, bodyParts, level, durationMinutes, exerciseIds, createdAt } = req.body;
  const plan = {
    planId,
    title,
    bodyParts,
    level,
    durationMinutes,
    exerciseIds,
    createdAt: createdAt ? new Date(createdAt) : new Date(),
  };
  const index = doc.customPlans.findIndex((p) => p.planId === planId);
  if (index >= 0) {
    doc.customPlans.splice(index, 1, plan);
  } else {
    doc.customPlans.push(plan);
  }
  await doc.save();
  res.status(201).json(toResponse(doc));
};

// @route DELETE /api/exercise/custom-plans/:planId
const deleteCustomPlan = async (req, res) => {
  const doc = await ExerciseProgress.findOne({ userId: req.user._id });
  const index = doc ? doc.customPlans.findIndex((p) => p.planId === req.params.planId) : -1;
  if (index < 0) {
    return res.status(404).json({ message: 'Plan not found' });
  }
  doc.customPlans.splice(index, 1);
  await doc.save();
  res.json(toResponse(doc));
};

// @route PUT /api/exercise/monthly-plan
// Replaces the whole monthly plan (level, start date, completed days) —
// changing level or restarting resets the days anyway.
const saveMonthlyPlan = async (req, res) => {
  const doc = await findOrCreate(req.user._id);
  const { level = null, startedAt = null, completedDays = [] } = req.body;
  doc.monthlyPlan = {
    level,
    startedAt: startedAt ? new Date(startedAt) : null,
    completedDays: [...new Set(completedDays)],
  };
  await doc.save();
  res.json(toResponse(doc));
};

module.exports = {
  getProgress,
  startChallenge,
  completeChallengeDay,
  saveCustomPlan,
  deleteCustomPlan,
  saveMonthlyPlan,
};
