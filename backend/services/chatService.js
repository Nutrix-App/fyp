const MealLog = require('../models/MealLog');
const { searchFoodDatabase } = require('../utils/foodDatabase');
const { pktDayRange, todayInPkt, pktDateStringFor, PKT_OFFSET_MS } = require('../utils/pktDate');
const geminiClient = require('./geminiClient');

// ---------------------------------------------------------------------------
// NutriBot RAG chat orchestration.
//
// Flow per user message (see CLAUDE.md "NutriBot — Gemini RAG Chat"):
//   1. classifyIntent()  -> Gemini call #1 (JSON): intent + entities
//   2. gatherContext()   -> REAL retrieval from the user's MealLog (+ a
//                           dummy food-DB lookup)
//   3. generateReply()   -> Gemini call #2 (text): friendly answer grounded
//                           in the retrieved context
// ---------------------------------------------------------------------------

const INTENTS = [
  'lookup', // "how many calories in biryani"
  'progress-summary', // "how did today go", "this week's totals"
  'budget-suggestion', // "what can I eat for my remaining calories"
  'comparison', // "biryani vs karahi"
  'swap', // "healthier alternative to X"
  'pattern-insight', // "how do weekends compare", trends
  'history-query', // "how many times did I eat X", "highest calorie meal"
  'general-chitchat', // greetings, thanks, off-topic
];

const DAY_MS = 24 * 60 * 60 * 1000;

/// Resolves the classifier's coarse `dateRange` token into concrete UTC
/// [start, end) instants plus a human label. Defaults to "today" (PKT).
const resolveRange = (token) => {
  const today = pktDayRange(todayInPkt());
  switch (token) {
    case 'yesterday': {
      const start = new Date(today.start.getTime() - DAY_MS);
      return { start, end: today.start, label: 'yesterday' };
    }
    case 'week':
      return {
        start: new Date(today.start.getTime() - 6 * DAY_MS),
        end: today.end,
        label: 'the last 7 days',
      };
    case 'month':
      return {
        start: new Date(today.start.getTime() - 29 * DAY_MS),
        end: today.end,
        label: 'the last 30 days',
      };
    case 'all':
      return {
        start: new Date(today.start.getTime() - 364 * DAY_MS),
        end: today.end,
        label: 'the last year',
      };
    case 'today':
    default:
      return { start: today.start, end: today.end, label: 'today' };
  }
};

const sumTotals = (meals) =>
  meals.reduce(
    (acc, m) => ({
      calories: acc.calories + (m.calories || 0),
      protein: acc.protein + (m.protein || 0),
      carbs: acc.carbs + (m.carbs || 0),
      fats: acc.fats + (m.fats || 0),
    }),
    { calories: 0, protein: 0, carbs: 0, fats: 0 }
  );

const round1 = (n) => Math.round(n * 10) / 10;

// ---------------------------------------------------------------------------
// Retrieval functions — all REAL (query the user's own MealLog) except
// searchFoodDatabase (dummy, see utils/foodDatabase.js).
// ---------------------------------------------------------------------------

/// Totals + macros for a date range, plus how many distinct PKT days had a
/// log and the per-logged-day calorie average.
const getMealLogSummary = async (userId, range) => {
  const meals = await MealLog.find({
    userId,
    loggedAt: { $gte: range.start, $lt: range.end },
  }).sort({ loggedAt: 1 });

  const totals = sumTotals(meals);
  const days = new Set(meals.map((m) => pktDateStringFor(m.loggedAt)));
  const loggedDays = days.size;

  return {
    periodLabel: range.label,
    totals: {
      calories: round1(totals.calories),
      protein: round1(totals.protein),
      carbs: round1(totals.carbs),
      fats: round1(totals.fats),
    },
    mealCount: meals.length,
    loggedDays,
    dailyAverageCalories: loggedDays ? round1(totals.calories / loggedDays) : 0,
    meals: meals.map((m) => ({
      dishName: m.dishName,
      calories: round1(m.calories),
      mealType: m.mealType,
      loggedAt: m.loggedAt,
    })),
  };
};

/// Weekday-vs-weekend calorie comparison and a coarse trend (first half vs
/// second half of the window) over the last [weeks] weeks.
const getMealLogPattern = async (userId, weeks = 4) => {
  const today = pktDayRange(todayInPkt());
  const start = new Date(today.start.getTime() - (weeks * 7 - 1) * DAY_MS);
  const range = { start, end: today.end };

  const meals = await MealLog.find({
    userId,
    loggedAt: { $gte: range.start, $lt: range.end },
  }).sort({ loggedAt: 1 });

  // Bucket per PKT calendar day.
  const byDay = new Map();
  for (const m of meals) {
    const key = pktDateStringFor(m.loggedAt);
    const entry = byDay.get(key) || { calories: 0, mealCount: 0, date: key };
    entry.calories += m.calories || 0;
    entry.mealCount += 1;
    byDay.set(key, entry);
  }
  const dayEntries = [...byDay.values()].sort((a, b) => a.date.localeCompare(b.date));

  const isWeekend = (dateStr) => {
    // Saturday (6) / Sunday (0) in PKT — parse the plain date at PKT noon.
    const d = new Date(`${dateStr}T12:00:00+05:00`);
    const dow = d.getUTCDay();
    return dow === 0 || dow === 6;
  };

  const weekdayDays = dayEntries.filter((e) => !isWeekend(e.date));
  const weekendDays = dayEntries.filter((e) => isWeekend(e.date));
  const avg = (arr) =>
    arr.length ? round1(arr.reduce((s, e) => s + e.calories, 0) / arr.length) : 0;

  const half = Math.floor(dayEntries.length / 2);
  const firstHalfAvg = avg(dayEntries.slice(0, half));
  const secondHalfAvg = avg(dayEntries.slice(half));
  let trend = 'not enough data';
  if (dayEntries.length >= 4) {
    if (secondHalfAvg > firstHalfAvg * 1.1) trend = 'rising';
    else if (secondHalfAvg < firstHalfAvg * 0.9) trend = 'falling';
    else trend = 'steady';
  }

  return {
    weeksAnalyzed: weeks,
    loggedDays: dayEntries.length,
    weekdayAverageCalories: avg(weekdayDays),
    weekendAverageCalories: avg(weekendDays),
    trend,
    firstHalfAverageCalories: firstHalfAvg,
    secondHalfAverageCalories: secondHalfAvg,
  };
};

/// Dynamic aggregation over the user's logged meals filtered by dish-name
/// substring(s) and a date range. Returns count / total / max / a capped
/// list — the LLM decides which figure answers the question.
const queryMealHistory = async (userId, { dishNames = [], range } = {}) => {
  const effectiveRange = range || resolveRange('month');
  const query = {
    userId,
    loggedAt: { $gte: effectiveRange.start, $lt: effectiveRange.end },
  };
  if (dishNames.length) {
    query.$or = dishNames
      .filter((d) => typeof d === 'string' && d.trim())
      .map((d) => ({ dishName: { $regex: escapeRegex(d.trim()), $options: 'i' } }));
    if (!query.$or.length) delete query.$or;
  }

  const meals = await MealLog.find(query).sort({ loggedAt: 1 });
  const totals = sumTotals(meals);
  let maxMeal = null;
  for (const m of meals) {
    if (!maxMeal || (m.calories || 0) > (maxMeal.calories || 0)) maxMeal = m;
  }

  return {
    periodLabel: effectiveRange.label,
    dishFilter: dishNames,
    count: meals.length,
    totalCalories: round1(totals.calories),
    highestCalorieMeal: maxMeal
      ? { dishName: maxMeal.dishName, calories: round1(maxMeal.calories), loggedAt: maxMeal.loggedAt }
      : null,
    meals: meals.slice(0, 20).map((m) => ({
      dishName: m.dishName,
      calories: round1(m.calories),
      mealType: m.mealType,
      loggedAt: m.loggedAt,
    })),
  };
};

const escapeRegex = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

// ---------------------------------------------------------------------------
// Gemini calls
// ---------------------------------------------------------------------------

const CLASSIFIER_SYSTEM = `You classify messages for NutriX, a Pakistani-food nutrition tracking app.
Return ONLY JSON, no prose, matching:
{
  "intent": one of ${JSON.stringify(INTENTS)},
  "dishNames": string[]  // dish/food names mentioned, [] if none
  "dateRange": one of ["today","yesterday","week","month","all",null],
  "needsMealData": boolean  // true if answering needs the user's own logged meals
}
Guidance: greetings/thanks/small-talk => "general-chitchat". "how did today go", "this week" => "progress-summary". "how many times did I eat X", "my highest calorie meal" => "history-query". "weekends vs weekdays", "am I improving" => "pattern-insight". "calories in X" => "lookup". "X or Y, which is better" => "comparison". "healthier version of X" => "swap". "what can I eat in N calories" => "budget-suggestion".`;

const REPLY_SYSTEM = `Tum NutriX ka nutrition-assistant ho — naam "NutriBot". User ka real data (jo unhone app mein log kiya hai) neeche context mein diya gaya hai.
- Friendly, concise reply do — Roman-Urdu / English mix, casual tone.
- Sirf diye gaye context aur general nutrition knowledge use karo. Agar context mein data nahi hai (ya user ne kuch track nahi kiya), saaf bata do — numbers invent mat karo.
- Kabhi restrictive ya extreme-diet advice mat do. Kabhi medical diagnosis mat karo.
- Agar message mein disordered-eating (starving, purging, obsessive calorie-cutting, self-harm) jaisi baat lage: gently, bina judgment ke, kisi qualified professional (doctor/registered dietitian) se baat karne ka mashwara do — koi diet ya calorie advice mat do.
- Response chhota rakho (2-5 sentences), zaroorat ho to ek short bullet list.`;

const FALLBACK_CLASSIFICATION = {
  intent: 'general-chitchat',
  dishNames: [],
  dateRange: null,
  needsMealData: false,
};

/// Gemini call #1. Never throws — a classifier blip falls back to
/// general-chitchat so the turn can still be answered.
const classifyIntent = async (message, history = []) => {
  const recent = history
    .slice(-4)
    .map((m) => `${m.sender === 'user' ? 'User' : 'Bot'}: ${m.text}`)
    .join('\n');
  const prompt = `${recent ? `Recent turns:\n${recent}\n\n` : ''}Message: ${message}`;

  try {
    const parsed = await geminiClient.generateJson({ system: CLASSIFIER_SYSTEM, prompt });
    const intent = INTENTS.includes(parsed.intent) ? parsed.intent : 'general-chitchat';
    return {
      intent,
      dishNames: Array.isArray(parsed.dishNames)
        ? parsed.dishNames.filter((d) => typeof d === 'string')
        : [],
      dateRange: ['today', 'yesterday', 'week', 'month', 'all'].includes(parsed.dateRange)
        ? parsed.dateRange
        : null,
      needsMealData: Boolean(parsed.needsMealData),
    };
  } catch (err) {
    console.warn('[chatService] intent classification failed, using fallback:', err.message);
    return { ...FALLBACK_CLASSIFICATION };
  }
};

/// Dispatches the classification to the retrieval functions and returns a
/// plain object the reply prompt can be built from.
const gatherContext = async (userId, classification) => {
  const { intent, dishNames, dateRange } = classification;
  const context = { intent };

  switch (intent) {
    case 'lookup':
    case 'comparison':
    case 'swap': {
      const terms = dishNames.length ? dishNames : [];
      context.foodDatabase = terms.length
        ? terms.map((t) => ({ query: t, matches: searchFoodDatabase(t) }))
        : [];
      context.note = 'foodDatabase values are rough estimates from a placeholder dataset.';
      break;
    }
    case 'progress-summary':
    case 'budget-suggestion': {
      const range = resolveRange(dateRange || 'today');
      context.mealSummary = await getMealLogSummary(userId, range);
      break;
    }
    case 'pattern-insight': {
      context.pattern = await getMealLogPattern(userId, 4);
      break;
    }
    case 'history-query': {
      const range = dateRange ? resolveRange(dateRange) : resolveRange('month');
      context.historyQuery = await queryMealHistory(userId, { dishNames, range });
      break;
    }
    case 'general-chitchat':
    default:
      // No retrieval — but if the classifier still flagged meal data, give
      // a light "today" summary so replies like "how am I doing?" work.
      if (classification.needsMealData) {
        context.mealSummary = await getMealLogSummary(userId, resolveRange('today'));
      }
      break;
  }
  return context;
};

/// Gemini call #2. Throws on API failure (the controller turns that into a
/// friendly 502).
const generateReply = async ({ message, context, history = [] }) => {
  const recent = history
    .slice(-6)
    .map((m) => `${m.sender === 'user' ? 'User' : 'NutriBot'}: ${m.text}`)
    .join('\n');

  const prompt = `Context (user's real data + lookups):
${JSON.stringify(context, null, 2)}

${recent ? `Conversation so far:\n${recent}\n\n` : ''}User: ${message}

NutriBot:`;

  return geminiClient.generateText({ system: REPLY_SYSTEM, prompt });
};

/// Full pipeline for one user message. [history] is the prior messages in
/// the conversation ({ sender, text }[]).
const respondToMessage = async ({ userId, message, history = [] }) => {
  const classification = await classifyIntent(message, history);
  const context = await gatherContext(userId, classification);
  const reply = await generateReply({ message, context, history });
  return { reply, classification, context };
};

module.exports = {
  INTENTS,
  resolveRange,
  getMealLogSummary,
  getMealLogPattern,
  queryMealHistory,
  searchFoodDatabase,
  classifyIntent,
  gatherContext,
  generateReply,
  respondToMessage,
};
