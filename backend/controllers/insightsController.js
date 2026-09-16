const MealLog = require('../models/MealLog');
const {
  todayInPkt,
  pktDayRange,
  pktLastNDaysRange,
  pktDateStringFor,
  PKT_OFFSET_MS,
} = require('../utils/pktDate');
const { goalsForUser } = require('../utils/healthMetrics');
const { buildInsights } = require('../utils/insightRules');

const sumTotals = (meals) =>
  meals.reduce(
    (acc, meal) => ({
      calories: acc.calories + meal.calories,
      protein: acc.protein + meal.protein,
      carbs: acc.carbs + meal.carbs,
      fats: acc.fats + meal.fats,
    }),
    { calories: 0, protein: 0, carbs: 0, fats: 0 }
  );

// @route GET /api/insights
// Rule-based nutrition suggestions for the authenticated user, derived
// from their logged meals (today + the last 7 PKT days) compared against
// their calorie/macro goals. No ML — see utils/insightRules.js. Goals
// are computed server-side from the user's setup stats
// (utils/healthMetrics.js); a profile that's missing stats yields
// `goals: null` and a single "finish your setup" card.
const getInsights = async (req, res) => {
  const goals = goalsForUser(req.user);

  const today = pktDayRange(todayInPkt());
  const week = pktLastNDaysRange(7);

  const [todayMeals, weekMeals] = await Promise.all([
    MealLog.find({
      userId: req.user._id,
      loggedAt: { $gte: today.start, $lt: today.end },
    }),
    MealLog.find({
      userId: req.user._id,
      loggedAt: { $gte: week.start, $lt: week.end },
    }),
  ]);

  const todayTotals = sumTotals(todayMeals);

  // Collapse the 7-day window into one entry per PKT calendar day that
  // had at least one meal, so insightRules can average over "logged
  // days" rather than all 7.
  const byDay = new Map();
  for (const meal of weekMeals) {
    const key = pktDateStringFor(meal.loggedAt);
    const day = byDay.get(key) || { calories: 0, protein: 0, carbs: 0, fats: 0, mealCount: 0 };
    day.calories += meal.calories;
    day.protein += meal.protein;
    day.carbs += meal.carbs;
    day.fats += meal.fats;
    day.mealCount += 1;
    byDay.set(key, day);
  }

  // Current hour in PKT (fixed UTC+5) — the server host's own timezone
  // is arbitrary, same reasoning as pktDate.js.
  const nowPktHour = new Date(Date.now() + PKT_OFFSET_MS).getUTCHours();

  const insights = buildInsights({
    goals,
    todayTotals,
    todayMealCount: todayMeals.length,
    todayMealTypes: todayMeals.map((meal) => meal.mealType),
    weekDays: [...byDay.values()],
    nowPktHour,
  });

  res.status(200).json({
    insights,
    goals, // null when the user's setup is incomplete
    todayTotals,
    generatedAt: new Date().toISOString(),
  });
};

module.exports = { getInsights };
