// Rule-based nutrition insights — plain threshold checks over a user's
// logged meals, no ML/AI (see CLAUDE.md, and the sibling client-side
// rule engine in frontend/lib/utils/nutrient_insight.dart, whose 80%
// "consistently low" threshold this reuses). Pure function: all data is
// passed in, nothing is fetched here — GET /api/insights
// (insightsController.js) does the DB work and calls this.

// A logged macro/calorie total counts as "low" below this fraction of
// its goal — same value nutrient_insight.dart uses on the History screen.
const LOW_NUTRIENT_RATIO = 0.8;
// Today's calories only flagged "over" past a small buffer, so being a
// few kcal above goal isn't nagged about.
const CALORIES_OVER_RATIO = 1.05;
// A single macro this far above its goal is worth a heads-up.
const HIGH_MACRO_RATIO = 1.2;
// Weekly-average calories this far over goal is a trend, not one bad day.
const TREND_OVER_RATIO = 1.1;
// Need at least this many logged days before a weekly average means much.
const MIN_TREND_DAYS = 3;
// "Under-eating" cards only make sense late in the day.
const EVENING_HOUR_PKT = 20;
const LOW_DAY_RATIO = 0.6;
// Skipping a main meal is only worth flagging once its usual window has
// clearly passed — otherwise "no breakfast yet" would fire at 7am.
const MISSED_BREAKFAST_HOUR_PKT = 11;
const MISSED_LUNCH_HOUR_PKT = 16;
const MISSED_DINNER_HOUR_PKT = 21;
// Keep the panel skimmable.
const MAX_CARDS = 5;

// Display order for the card list.
const TYPE_RANK = { warning: 0, suggestion: 1, prompt: 2, positive: 3 };

const round = (n) => Math.round(n);

// 'breakfast' -> 'breakfast'; ['breakfast','lunch'] -> 'breakfast or lunch';
// three items -> 'breakfast, lunch or dinner'.
const joinWithOr = (items) => {
  if (items.length === 1) return items[0];
  return `${items.slice(0, -1).join(', ')} or ${items[items.length - 1]}`;
};

/**
 * @param {object}   args
 * @param {{calorieGoal:number, proteinGoalG:number, carbsGoalG:number,
 *          fatsGoalG:number} | null} args.goals  null when the user's
 *          setup is incomplete (see goalsForUser in healthMetrics.js).
 * @param {{calories:number, protein:number, carbs:number, fats:number}} args.todayTotals
 * @param {number}   args.todayMealCount  meals logged today (PKT).
 * @param {string[]} [args.todayMealTypes]  mealType of each meal logged
 *          today (PKT) — e.g. ['breakfast', 'snack'] — used to flag a
 *          skipped main meal. Optional/defaults to [] for callers that
 *          don't have it yet.
 * @param {Array<{calories:number, protein:number, carbs:number,
 *          fats:number}>} args.weekDays  one entry per day in the last 7
 *          PKT days that had >= 1 meal (today included if it has meals).
 * @param {number}   args.nowPktHour  0-23, current hour in PKT.
 * @returns {Array<{id:string, type:'warning'|'suggestion'|'positive'|'prompt',
 *          nutrient:'calories'|'protein'|'carbs'|'fats'|null, message:string}>}
 */
const buildInsights = ({
  goals,
  todayTotals,
  todayMealCount,
  todayMealTypes = [],
  weekDays,
  nowPktHour,
}) => {
  if (!goals) {
    return [
      {
        id: 'setup-incomplete',
        type: 'prompt',
        nutrient: null,
        message:
          'Finish your profile setup (age, height, weight, activity level and goal) so NutriX can tailor these insights to you.',
      },
    ];
  }

  const loggedDays = weekDays.length;

  if (todayMealCount === 0 && loggedDays === 0) {
    return [
      {
        id: 'no-data',
        type: 'prompt',
        nutrient: null,
        message: 'Log your first meal to start getting personalised nutrition insights.',
      },
    ];
  }

  const { calorieGoal, proteinGoalG, carbsGoalG, fatsGoalG } = goals;
  const cards = [];

  // ---------- today ----------
  if (todayMealCount === 0) {
    cards.push({
      id: 'no-meals-today',
      type: 'prompt',
      nutrient: null,
      message:
        "You haven't logged anything today yet. Add a meal to keep today's nutrition on track.",
    });
  } else {
    const { calories, protein, carbs, fats } = todayTotals;

    if (calories > calorieGoal * CALORIES_OVER_RATIO) {
      cards.push({
        id: 'calories-over',
        type: 'warning',
        nutrient: 'calories',
        message: `You're ${round(calories - calorieGoal)} kcal over today's goal (${round(
          calories
        )} / ${calorieGoal} kcal). Keep tomorrow's meals lighter to balance it out.`,
      });
    }

    if (protein < proteinGoalG * LOW_NUTRIENT_RATIO) {
      cards.push({
        id: 'protein-low',
        type: 'suggestion',
        nutrient: 'protein',
        message: `You're low on protein today (${round(
          protein
        )}g of ${proteinGoalG}g). Add a protein source like chicken, lentils (daal), eggs or yogurt.`,
      });
    } else if (protein >= proteinGoalG) {
      cards.push({
        id: 'protein-goal-met',
        type: 'positive',
        nutrient: 'protein',
        message: `Nice work — you've hit your protein goal today (${round(
          protein
        )}g). Good for muscle recovery and staying full.`,
      });
    }

    if (carbs > carbsGoalG * HIGH_MACRO_RATIO) {
      cards.push({
        id: 'carbs-high',
        type: 'suggestion',
        nutrient: 'carbs',
        message: `Carbs are running high today (${round(
          carbs
        )}g of ${carbsGoalG}g). Go easy on rice and roti in your next meal and add more vegetables or protein.`,
      });
    }

    if (fats > fatsGoalG * HIGH_MACRO_RATIO) {
      cards.push({
        id: 'fats-high',
        type: 'suggestion',
        nutrient: 'fats',
        message: `Fat intake is high today (${round(
          fats
        )}g of ${fatsGoalG}g). Prefer grilled or baked options over fried for the rest of the day.`,
      });
    }

    if (nowPktHour >= EVENING_HOUR_PKT && calories > 0 && calories < calorieGoal * LOW_DAY_RATIO) {
      cards.push({
        id: 'calories-low-evening',
        type: 'suggestion',
        nutrient: 'calories',
        message: `You've only logged ${round(
          calories
        )} kcal today, well under your ${calorieGoal} kcal goal. If you're still hungry, a balanced meal beats going to bed under-fuelled.`,
      });
    }

    // Skipped main meal(s) — only checked once something has already been
    // logged today (a total-zero day is covered by 'no-meals-today' above,
    // which is the more useful message for that case).
    const missedMainMeals = [];
    if (nowPktHour >= MISSED_BREAKFAST_HOUR_PKT && !todayMealTypes.includes('breakfast')) {
      missedMainMeals.push('breakfast');
    }
    if (nowPktHour >= MISSED_LUNCH_HOUR_PKT && !todayMealTypes.includes('lunch')) {
      missedMainMeals.push('lunch');
    }
    if (nowPktHour >= MISSED_DINNER_HOUR_PKT && !todayMealTypes.includes('dinner')) {
      missedMainMeals.push('dinner');
    }
    if (missedMainMeals.length > 0) {
      cards.push({
        id: 'missed-main-meal',
        type: 'prompt',
        nutrient: null,
        message: `Looks like you haven't logged ${joinWithOr(
          missedMainMeals
        )} today. Regular meals help keep your energy and metabolism steady, so try not to skip them.`,
      });
    }
  }

  // ---------- 7-day trends ----------
  if (loggedDays >= MIN_TREND_DAYS) {
    const avg = (key) => weekDays.reduce((sum, day) => sum + day[key], 0) / loggedDays;
    const avgCalories = avg('calories');
    const avgProtein = avg('protein');

    if (avgProtein < proteinGoalG * LOW_NUTRIENT_RATIO) {
      cards.push({
        id: 'protein-trend-low',
        type: 'suggestion',
        nutrient: 'protein',
        message: `Over the last ${loggedDays} logged days your protein has averaged ${round(
          avgProtein
        )}g a day — below your ${proteinGoalG}g target. Try to include a protein source in every meal.`,
      });
    }

    if (avgCalories > calorieGoal * TREND_OVER_RATIO) {
      cards.push({
        id: 'calories-trend-over',
        type: 'warning',
        nutrient: 'calories',
        message: `Your daily calories have averaged ${round(
          avgCalories
        )} kcal over the last ${loggedDays} logged days, above your ${calorieGoal} kcal goal. Smaller portions can help close the gap.`,
      });
    }
  } else if (loggedDays >= 1) {
    cards.push({
      id: 'logging-sparse',
      type: 'prompt',
      nutrient: null,
      message: `You've logged meals on only ${loggedDays} of the last 7 days. Log consistently for insights that reflect your whole week.`,
    });
  }

  // A 7-day trend card supersedes its same-nutrient "today" version —
  // the pattern is the more useful message, no need to show both.
  const ids = new Set(cards.map((card) => card.id));
  let result = cards;
  if (ids.has('protein-trend-low')) result = result.filter((card) => card.id !== 'protein-low');
  if (ids.has('calories-trend-over')) result = result.filter((card) => card.id !== 'calories-over');

  return result
    .map((card, index) => ({ card, index }))
    .sort((a, b) => TYPE_RANK[a.card.type] - TYPE_RANK[b.card.type] || a.index - b.index)
    .map((entry) => entry.card)
    .slice(0, MAX_CARDS);
};

module.exports = {
  buildInsights,
  LOW_NUTRIENT_RATIO,
  CALORIES_OVER_RATIO,
  HIGH_MACRO_RATIO,
  TREND_OVER_RATIO,
  MIN_TREND_DAYS,
  EVENING_HOUR_PKT,
  LOW_DAY_RATIO,
  MISSED_BREAKFAST_HOUR_PKT,
  MISSED_LUNCH_HOUR_PKT,
  MISSED_DINNER_HOUR_PKT,
  MAX_CARDS,
};
