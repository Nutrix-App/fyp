const whichFood = require('../utils/whichFood');
const MealLog = require('../models/MealLog');
const { searchManualFoods } = require('../utils/foodSearch');
const { pktDayRange, todayInPkt, pktDateStringFor, PKT_OFFSET_MS } = require('../utils/pktDate');
const { applyProfileFields } = require('../utils/applyProfileFields');
const { effectiveAge } = require('../utils/age');
const geminiClient = require('./geminiClient');
const mealLogChat = require('./mealLogChat');
const quickReply = require('./quickReply');
const { goalsForUser } = require('../utils/healthMetrics');

// ---------------------------------------------------------------------------
// NutriBot RAG chat orchestration.
//
// Flow per user message (see CLAUDE.md "NutriBot — Gemini RAG Chat"):
//   1. classifyIntent()  -> Gemini call #1 (JSON): intent + entities
//   2. gatherContext()   -> REAL retrieval from the user's MealLog (+ a
//                           lookup in the 2,488-food list, ManualFood),
//                           or nothing for app_help/profile_update
//   0. quickAnswer()     -> common messages (salam, "aaj ka workout", "aaj
//                           kaisa raha", "lunch mein 2 roti add karo") are
//                           answered by plain code, no Gemini at all
//   3. generateReply()   -> Gemini call #2 (text): friendly answer grounded
//                           in the retrieved context. Skipped for
//                           profile_update, which uses deterministic
//                           templates instead (see "Profile-update
//                           confirmation flow" below) — correctness there
//                           matters more than phrasing, and a template
//                           can't be mis-worded by the model.
// ---------------------------------------------------------------------------

const INTENTS = [
  'lookup', // "how many calories in biryani"
  'progress-summary', // "how did today go", "this week's totals"
  'budget-suggestion', // "what can I eat for my remaining calories"
  'comparison', // "biryani vs karahi"
  'swap', // "healthier alternative to X"
  'pattern-insight', // "how do weekends compare", trends
  'history-query', // "how many times did I eat X", "highest calorie meal"
  'app_help', // "how does photo scanning work", "what is Insights"
  'profile_update', // "change my weight to 70kg"
  'log_meal', // "add 2 gulab jamun to my lunch"
  'workout_today', // "which exercise should I do today"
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
// Retrieval functions — all REAL: the user's own MealLog, and the 2,488-food
// list (ManualFood) that Manual Log also searches.
// ---------------------------------------------------------------------------

/// NutriBot's food lookup: the same 2,488-food list Manual Log uses, so a
/// re-import of the list changes NutriBot's answers too. Values are per
/// 100 g.
const searchFoodDatabase = async (query, limit = 5) => {
  const foods = await searchManualFoods(query, { limit, allWords: true });
  return foods.map((f) => ({
    name: f.dishName,
    urduName: f.urduName,
    per100g: { calories: f.calories, protein: f.protein, carbs: f.carbs, fats: f.fats },
    source: f.matchedDataset ?? null,
  }));
};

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
// Profile-update confirmation flow (multi-turn).
//
// This is deliberately NOT LLM-controlled end-to-end: Gemini's job is only
// to DETECT the intent and EXTRACT {field, value} (call #1). Everything
// that decides whether the user's profile actually changes — bounds
// validation, the confirm/cancel state machine, and the exact wording of
// the confirm/applied/cancelled messages — is plain deterministic code.
// That's what makes "no update happens until the user explicitly confirms"
// an actual guarantee rather than something hoping the model behaves.
// ---------------------------------------------------------------------------

// Same bounds as the Setup / Profile -> Edit Stats screens (see CLAUDE.md's
// "Age/Height/Weight realistic bounds" decision) — no upper bound on
// height, since an arbitrary max was judged wrong there too.
const PROFILE_FIELD_BOUNDS = {
  age: { min: 1, max: 120, integer: true, label: 'age' },
  height: { min: 50, max: null, integer: false, label: 'height (cm)' },
  weight: { min: 20, max: 300, integer: false, label: 'weight (kg)' },
  targetWeight: { min: 20, max: 300, integer: false, label: 'target weight (kg)' },
};

const PROFILE_FIELD_ENUMS = {
  activityLevel: {
    values: ['sedentary', 'light', 'moderate', 'active'],
    label: 'activity level',
  },
  goal: {
    values: ['lose_weight', 'maintain_weight', 'gain_weight'],
    label: 'goal',
  },
};

const profileFieldLabel = (field) =>
  PROFILE_FIELD_BOUNDS[field]?.label || PROFILE_FIELD_ENUMS[field]?.label || field;

const formatProfileValue = (field, value) => {
  if (value === null || value === undefined) return 'not set';
  if (field === 'goal' || field === 'activityLevel') return String(value).replace(/_/g, ' ');
  return String(value);
};

/// Validates a proposed profile_update against the same bounds the Setup
/// screen enforces. Returns `{valid: true, field, oldValue, newValue}` or
/// `{valid: false, field, oldValue, attemptedValue, reason}` — never
/// throws (an unrecognized field is just an invalid result, not an error).
const validateProfileUpdate = (field, rawValue, user) => {
  const oldValue = field === 'age' ? effectiveAge(user) : field ? (user[field] ?? null) : null;

  // With a date of birth saved, the age is worked out from it every year,
  // so a typed age would just be overwritten — point them to Birthday.
  if (field === 'age' && user.dateOfBirth) {
    return { valid: false, field, oldValue, attemptedValue: rawValue, reason: 'comes from your date of birth', fromDob: true };
  }

  if (!field || !UPDATABLE_FIELDS.includes(field)) {
    return { valid: false, field, oldValue: null, attemptedValue: rawValue, reason: "field wasn't recognized" };
  }

  const enumSpec = PROFILE_FIELD_ENUMS[field];
  if (enumSpec) {
    const normalized = typeof rawValue === 'string' ? rawValue.trim().toLowerCase() : rawValue;
    if (!enumSpec.values.includes(normalized)) {
      return {
        valid: false,
        field,
        oldValue,
        attemptedValue: rawValue,
        reason: `must be one of: ${enumSpec.values.join(', ')}`,
      };
    }
    return { valid: true, field, oldValue, newValue: normalized };
  }

  const bounds = PROFILE_FIELD_BOUNDS[field];
  const num = Number(rawValue);
  if (rawValue === null || rawValue === undefined || !Number.isFinite(num)) {
    return { valid: false, field, oldValue, attemptedValue: rawValue, reason: 'must be a number' };
  }
  if (num < bounds.min || (bounds.max !== null && num > bounds.max)) {
    const range = bounds.max !== null ? `${bounds.min}-${bounds.max}` : `at least ${bounds.min}`;
    return {
      valid: false,
      field,
      oldValue,
      attemptedValue: rawValue,
      reason: `must be ${range}`,
    };
  }

  return { valid: true, field, oldValue, newValue: bounds.integer ? Math.round(num) : num };
};

// The templates come in English and Roman Urdu, picked from the user's own
// words (detectReplyLanguage) — still deterministic, never Gemini-written.
// Urdu-script messages get Roman Urdu, the closest of the two.
const ROMAN_URDU_MARKERS = new Set([
  'mera', 'meri', 'mere', 'mujhe', 'ko', 'kar', 'karo', 'kardo', 'karein', 'kr', 'krdo',
  'hai', 'hain', 'haan', 'han', 'nahi', 'nahin', 'kya', 'se', 'ka', 'ki', 'ke', 'aur',
  'theek', 'thik', 'bilkul', 'yaar', 'yar', 'mat', 'rehne', 'wazan', 'umar', 'chahiye',
  'kal', 'batana', 'abhi', 'acha', 'achha',
]);
const ENGLISH_MARKERS = new Set([
  'yes', 'yeah', 'yep', 'no', 'nope', 'cancel', 'sure', 'please', 'change', 'set',
  'update', 'my', 'to', 'the', 'is', 'it', 'dont', 'not', 'later',
  'what', 'which', 'should', 'today', 'add', 'log', 'for', 'of', 'do',
]);

/// 'roman' or 'en' for a message; [fallback] when the message gives no
/// sign (e.g. just "ok" or "confirm").
const detectReplyLanguage = (message, fallback = 'roman') => {
  const text = String(message || '');
  if (/[\u0600-\u06FF]/.test(text)) return 'roman';
  const tokens = text.toLowerCase().match(/[a-z]+/g) || [];
  if (tokens.some((t) => ROMAN_URDU_MARKERS.has(t))) return 'roman';
  if (tokens.some((t) => ENGLISH_MARKERS.has(t))) return 'en';
  return fallback;
};

const confirmationPromptMessage = (v, lang = 'roman') => {
  const label = profileFieldLabel(v.field);
  const from = formatProfileValue(v.field, v.oldValue);
  const to = formatProfileValue(v.field, v.newValue);
  return lang === 'en'
    ? `Just to check, should I change your ${label} from ${from} to ${to}?`
    : `Bas confirm kar dein, aap ka ${label} ${from} se ${to} kar doon?`;
};

const rejectionMessage = (v, lang = 'roman') => {
  if (v.fromDob) {
    return lang === 'en'
      ? 'Your age is worked out from your date of birth, so it updates by itself. To change it, edit your Birthday in Profile.'
      : 'Aap ki umar aap ki date of birth se khud calculate hoti hai. Badalni ho to Profile mein Birthday edit karein.';
  }
  return lang === 'en'
    ? `I couldn't make that change because ${profileFieldLabel(v.field)} ${v.reason}. Try again with a valid value.`
    : `Yeh update nahi ho saka, kyunke ${profileFieldLabel(v.field)} ${v.reason}. Sahi value ke saath dobara try karein.`;
};

const appliedMessage = (pending, lang = 'roman') => {
  const label = profileFieldLabel(pending.field);
  const to = formatProfileValue(pending.field, pending.newValue);
  return lang === 'en'
    ? `Done! Your ${label} is now ${to}.`
    : `Ho gaya! Aap ka ${label} ab ${to} hai.`;
};

const cancelledMessage = (lang = 'roman') =>
  lang === 'en' ? "Okay, I didn't change anything." : 'Theek hai, update nahi kiya.';

const unclearConfirmationMessage = (pending, lang = 'roman') => {
  const label = profileFieldLabel(pending.field);
  const to = formatProfileValue(pending.field, pending.newValue);
  return lang === 'en'
    ? `Sorry, I didn't catch that. Should I change your ${label} to ${to}? Yes or no?`
    : `Maaf kijiye, samajh nahi aaya. Aap ka ${label} ${to} kar doon? Haan ya nahi?`;
};

// Word/phrase lists kept short and unambiguous on purpose — a deterministic
// keyword match is what lets this be tested exactly, and is what "the next
// message is interpreted ONLY as a confirm-response" actually relies on.
const AFFIRMATIVE_WORDS = ['haan', 'han', 'ha', 'yes', 'yep', 'yeah', 'confirm', 'ok', 'okay', 'sure', 'done'];
const AFFIRMATIVE_PHRASES = [' theek hai ', ' sahi hai ', ' kar do ', ' bilkul '];
const NEGATIVE_WORDS = ['nahi', 'nahin', 'no', 'nope', 'cancel', 'dont'];
const NEGATIVE_PHRASES = [' mat karo ', ' rehne do ', ' do not '];

/// Classifies a reply to a pending confirmation as 'yes' / 'no' / 'unclear'.
/// Deliberately NOT a Gemini call — see the section comment above.
const classifyConfirmResponse = (message) => {
  const tokens = String(message || '').toLowerCase().match(/[a-z]+/g) || [];
  if (!tokens.length) return 'unclear';
  const tokenSet = new Set(tokens);
  const joined = ` ${tokens.join(' ')} `;

  const isNegative =
    NEGATIVE_WORDS.some((w) => tokenSet.has(w)) || NEGATIVE_PHRASES.some((p) => joined.includes(p));
  if (isNegative) return 'no';

  const isAffirmative =
    AFFIRMATIVE_WORDS.some((w) => tokenSet.has(w)) || AFFIRMATIVE_PHRASES.some((p) => joined.includes(p));
  if (isAffirmative) return 'yes';

  return 'unclear';
};

/// Handles the turn AFTER a profile_update confirmation prompt — called by
/// chatController instead of the normal classify/gather/generate pipeline
/// whenever the conversation has a `pendingConfirmation`. Never calls
/// Gemini (see section comment).
const CHANGE_WORDS = /\b(lekin|magar|but|instead|bajaye|bajae|jagah|jaga|replace|change|badal|balke|balki)\b/i;
const asksForChange = (message, pending) => {
  const text = String(message || '').toLowerCase();
  if (/\d/.test(text) || CHANGE_WORDS.test(text)) return true;
  return ['breakfast', 'lunch', 'dinner', 'snack'].some((m) => m !== pending.mealType && text.includes(m));
};

// "snack mein add kar do", "add it to dinner": the message itself says to
// save, so a corrected meal is saved at once instead of asked about again.
// "add mat karo" / "don't add" is not an instruction to save.
const ADD_WORDS = /\b(add|daal|daalo|daldo|dal do|kar do|kardo|kar dein|kardein|save|log)\b/i;
const NOT_WORDS = /\b(mat|don'?t|do not|dont)\b/i;
const tellsToAdd = (message) => {
  const text = String(message || '');
  return !NOT_WORDS.test(text) && (ADD_WORDS.test(text) || classifyConfirmResponse(text) === 'yes');
};

/// The two answer buttons the app shows under a question that waits for
/// yes/no. Tapping one sends its words, which read as yes / no.
const confirmChoices = (kind, lang) => {
  const en = lang === 'en';
  if (kind === 'mealType') return { options: ['Breakfast', 'Lunch', 'Dinner', 'Snack'], no: en ? 'No' : 'Nahi' };
  if (kind === 'meal') return en ? { yes: 'Yes, add it', no: 'No' } : { yes: 'Haan, add karo', no: 'Nahi' };
  return en ? { yes: 'Yes, change it', no: 'No' } : { yes: 'Haan, kar do', no: 'Nahi' };
};

/// The buttons for a meal on offer: one per meal while the meal isn't
/// known yet, else yes / no.
const mealChoices = (pending) =>
  confirmChoices(pending.mealType ? 'meal' : 'mealType', pending.language);

// "Haan aur ek chai bhi": more food, not just a yes.
const MORE_WORDS = /\b(aur|bhi|and|also|plus|saath|sath|with)\b/i;

const handleMealConfirmation = async ({ user, pending, message }) => {
  const decision = classifyConfirmResponse(message);
  const lang = detectReplyLanguage(message, pending.language || 'roman');

  // "paratha ki jagah puri", "simple paratha, dal paratha nahi": one food on
  // offer is swapped in code, the others and the amounts stay. If the
  // message also says to add it, it is saved; else the new offer is shown.
  const swap = await mealLogChat.swapInOffer(pending, message);
  if (swap && swap.failed) return { change: true };
  if (swap) {
    const next = swap.pending;
    if (next.mealType && tellsToAdd(message)) {
      await mealLogChat.saveMeal(user._id, next);
      return { reply: mealLogChat.savedMessage(next, lang), clearPending: true, mealsLogged: true };
    }
    return { reply: mealLogChat.listMeal(next, lang), clearPending: false, pending: next };
  }
  // A food that isn't on offer ("haan aur ek chai bhi"): read it as a new
  // request (the classifier sees the offer in the chat), never as a plain
  // yes or no.
  if (
    (decision === 'unclear' || MORE_WORDS.test(String(message || ''))) &&
    (await mealLogChat.newFoodNamed(pending, message))
  ) {
    return { change: true };
  }

  // Waiting for the meal: naming one (a button, or typed) saves it, since
  // the foods and calories were already shown with the question.
  if (!pending.mealType) {
    const text = String(message || '');
    const named = mealLogChat.mealTypesSaid(text);
    if (/\d/.test(text) || CHANGE_WORDS.test(text) || named.length > 1) return { change: true };
    if (named.length === 1) {
      const chosen = { ...pending, mealType: named[0] };
      await mealLogChat.saveMeal(user._id, chosen);
      return { reply: mealLogChat.savedMessage(chosen, lang), clearPending: true, mealsLogged: true };
    }
    if (decision === 'no') {
      const reply = lang === 'en' ? "Okay, I didn't add anything." : 'Theek hai, kuch add nahi kiya.';
      return { reply, clearPending: true };
    }
    return { reply: mealLogChat.askMealType(pending, lang), clearPending: false };
  }

  // "haan lekin dinner mein" or "nahi, 3 karo" asks for a different meal,
  // so it must not save (or drop) the one on offer: read it as a new request.
  if (asksForChange(message, pending)) return { change: true };

  if (decision === 'yes') {
    await mealLogChat.saveMeal(user._id, pending);
    return { reply: mealLogChat.savedMessage(pending, lang), clearPending: true, mealsLogged: true };
  }
  if (decision === 'no') {
    const reply = lang === 'en' ? "Okay, I didn't add anything." : 'Theek hai, kuch add nahi kiya.';
    return { reply, clearPending: true };
  }
  return { reply: mealLogChat.listMeal(pending, lang), clearPending: false };
};

/// The buttons under "which roti?" / "which juice?": one per kind, and "Nahi".
const choiceButtons = (choice) => ({
  options: whichFood.optionsFor(choice.kind).map((o) => o.label),
  no: choice.language === 'en' ? 'No' : 'Nahi',
});

/// The answer to "which roti?" (or juice, lassi...). Returns the next step ({ reply, pendingMeal,
/// pendingChoice }), or null when the message is a new request instead.
const handleRotiChoice = async ({ choice, message }) => {
  const lang = detectReplyLanguage(message, choice.language || 'roman');
  const picked = whichFood.pickOption(choice.kind, message);
  if (picked) return mealLogChat.chooseRoti(choice, picked.dishName);
  if (classifyConfirmResponse(message) === 'no') {
    return { reply: lang === 'en' ? "Okay, I didn't add anything." : 'Theek hai, kuch add nahi kiya.', pendingMeal: null, pendingChoice: null };
  }
  // A short unclear reply: ask again. Anything longer is a new request.
  if (String(message).trim().split(/\s+/).length <= 3) {
    return { reply: whichFood.questionFor(choice.kind, choice.language || lang), pendingMeal: null, pendingChoice: choice };
  }
  return null;
};

const handleConfirmationResponse = async ({ user, pending, message }) => {
  const decision = classifyConfirmResponse(message);
  // The reply's own language, else the language of the original request.
  const lang = detectReplyLanguage(message, pending.language || 'roman');

  if (decision === 'yes') {
    await applyProfileFields(user, { [pending.field]: pending.newValue });
    return { reply: appliedMessage(pending, lang), clearPending: true };
  }
  if (decision === 'no') {
    return { reply: cancelledMessage(lang), clearPending: true };
  }
  return { reply: unclearConfirmationMessage(pending, lang), clearPending: false };
};

// ---------------------------------------------------------------------------
// Gemini calls
// ---------------------------------------------------------------------------

// Fields NutriBot is allowed to change via the profile_update flow — same
// set the User Setup / Profile -> Edit Stats screens collect. Gender is
// deliberately excluded (task-spec's field list doesn't include it).
const UPDATABLE_FIELDS = ['weight', 'height', 'age', 'targetWeight', 'activityLevel', 'goal'];

const CLASSIFIER_SYSTEM = `You classify messages for NutriX, a Pakistani-food nutrition tracking app.
Return ONLY JSON, no prose, matching:
{
  "intent": one of ${JSON.stringify(INTENTS)},
  "dishNames": string[]  // dish/food names mentioned, [] if none
  "dateRange": one of ["today","yesterday","week","month","all",null],
  "needsMealData": boolean  // true if answering needs the user's own logged meals
  "updateField": one of ${JSON.stringify(UPDATABLE_FIELDS)} or null  // only for profile_update
  "items": [{"name": string, "quantity": number|null, "unit": "g"|"piece"|"katori"|"plate"|"chamach"|"cup"|"glass"|"ml"|null, "size": "small"|"medium"|"large"|null}]  // only for log_meal; name = the food in English or Roman Urdu; never guess a quantity or unit the user did not give: "biryani add karo" => quantity null, unit null (do NOT fill in 1 plate); "aadhi plate" => 0.5 plate; breads are counted: "2 roti" => name "roti", quantity 2, unit null; "1 bari naan" => size "large"; keep the bread's own words ("makki ki roti", "roti") and never pick a kind of roti the user didn't say; drinks are counted by cup or glass: "1 glass lassi" => name "lassi", quantity 1, unit "glass"; "2 cup chai" => unit "cup"; "1 bara glass juice" => size "large"; "250 ml" => quantity 250, unit "ml"; "1 liter" => quantity 1000, unit "ml"; keep the drink's own words ("juice", "lassi", "chai", "mango lassi") and never pick a kind the user didn't say
  "mealType": "breakfast"|"lunch"|"dinner"|"snack"|null  // only for log_meal, and only when the user names the meal; never guess it from the time of day
  "reply": string|null  // ONLY when intent is "app_help", or "general-chitchat" with needsMealData false: your full reply to the user, written by the REPLY RULES below. null for every other intent
  "updateValue": number|string|null  // only for profile_update, already normalized to the app's canonical unit — weight/targetWeight in kg, height in cm, age as whole years, activityLevel as one of ["sedentary","light","moderate","active"], goal as one of ["lose_weight","maintain_weight","gain_weight"]
}
Guidance: greetings/thanks/small-talk => "general-chitchat". "how did today go", "this week" => "progress-summary". "how many times did I eat X", "my highest calorie meal" => "history-query". "weekends vs weekdays", "am I improving" => "pattern-insight". "calories in X" => "lookup". "X or Y, which is better" => "comparison". "healthier version of X" => "swap". "what can I eat in N calories" => "budget-suggestion". Questions about how the NutriX APP ITSELF works (photo scanning, portion question, manual logging, Insights, History, what a feature does) => "app_help". The user asking to change their OWN profile stat (weight/height/age/target weight/activity level/goal) => "profile_update", with updateField + updateValue set (convert units yourself — e.g. "1.75m" -> height 175, "154 lbs" -> weight ~70). The user asking which exercise/workout to do (today or next) => "workout_today". The user asking to add/log food they ate => "log_meal". If they are answering your question about a missing amount, it is still "log_meal": include every item from the recent turns with the amounts now known. If they correct a food you offered ("paratha ki jagah puri", "simple paratha, dal paratha nahi", "puri instead of paratha"), it is still "log_meal": return the whole corrected list, keep the other foods and their amounts, and use the user's own words for the new food ("simple paratha", "puri").`;

// Set after REPLY_SYSTEM below: the classifier also writes the reply for
// chit-chat and app questions, so those need one Gemini call, not two.
let CLASSIFIER_WITH_REPLY;

// Static NutriX feature-knowledge for the "app_help" intent — summarized
// from CLAUDE.md so NutriBot can answer "how does the app work" questions
// without any database lookup. Keep this in sync with CLAUDE.md when a
// user-facing feature meaningfully changes.
const APP_FEATURES_KNOWLEDGE = `NUTRIX APP FEATURES (reference knowledge — use this ONLY when the user is asking how NutriX itself works; ignore it otherwise):
- Photo-based food logging: user photographs a plate (Log -> Analyzing -> Confirm & Log). Pipeline: EfficientNet-B0 classifies the dish (47 classes: 46 dishes + other — 46 supported Pakistani/South-Asian dishes plus an "other" catch-all for unsupported food), and a U-Net model segments the food area. From how much of the photo the food covers, the app SUGGESTS a portion for that dish: a number of pieces (e.g. gulab jamun, eggs, kebabs), katori or plate (curries, daal, rice dishes, halwas — the user picks "Katori ya Plate?" and the amount, and the app remembers their last choice per dish), or chamach (chutney). On Confirm & Log the user confirms or changes the portion in one tap and the grams/calories update live; a researched per-dish calories/macros table gives the final numbers. If two dishes look alike, the app offers the other one; if the dish is unsupported or the model is unsure, it suggests likely dishes or guides the user to log it manually instead of giving a wrong result. On Confirm & Log, "Add More Food" adds more items to the same meal (scan another photo or search the food list); each item is saved as its own log under the same meal type.
- Manual Log: browse about 2,500 foods (2,488, from the consolidated food list) by category (Rice & Biryani, Chicken & Meat, Vegetables & Curries, Lentils & Beans, Breads, Sweets & Desserts, Drinks, Fruits, Dairy, Snacks, Chutney & Sauces, Other — worked out from the food names), see recently picked foods, or search by English name or Roman Urdu name (e.g. "Meethi Lassi"), enter the grams eaten and see live calories/macros (per-100 g values x grams / 100), and log it — for when a photo isn't practical or the dish isn't recognized. Photos cover 46 dishes; if the user picks one of those 46 in Manual Log, the app asks the same portion question as the photo path (pieces, katori or plate, chamach), so both give the same calories. Breads (roti, naan, paratha, puri, bread slices) are counted instead: how many and Small/Medium/Large (one piece's grams from USDA FoodData Central, e.g. a medium roti 40 g). Drinks (chai, coffee, lassi, juice, milk, sharbat, shakes, soft drinks, water) are counted by cup or glass: how many and Small/Medium/Large (a medium cup or glass is 250 ml, from the Pakistan Dietary Guidelines; grams from ml with USDA weights). Several foods can be added to one meal, and the meal type (Breakfast/Lunch/Dinner/Snack) is chosen before saving.
- Home Dashboard: today's calories vs goal (a ring + remaining/over indicator), carbs/protein/fats progress bars, per-meal-type cards (Breakfast/Lunch/Dinner/Snack), a Weekly Consistency strip (7-day heat-map of how many days were within the calorie goal + a day streak), and a preview of Nutrition Insights.
- History: a weekly calorie chart against the goal, a Nutrient Insight card (flags a macro that's been consistently low), and a Recent Logs list per meal (dish, date, calories, whether it was within range or over the limit).
- Nutrition Insights: rule-based (no AI) suggestion cards computed from real logged meals vs. the user's goals — e.g. calories over/under, protein too low, sparse logging. Shown as a Home-dashboard section and a full standalone list.
- NutriBot (this chatbot): a floating chat bubble available from any main screen, backed by Google Gemini with real access to the user's own logged meals (never guesses/invents data) — can summarize progress, answer "how many times did I eat X", look up and compare foods from the same 2,488-food list Manual Log uses (per 100 g), add a meal when asked (e.g. "add 2 gulab jamun to lunch" or "200 grams daal for dinner" — it shows the food, grams and calories and saves only after the user says yes; if the user didn't say which meal, it asks, with a button for Breakfast, Lunch, Dinner and Snack; if the user corrects it and says to add it, e.g. "nahi, snack mein add kar do", it saves straight away; the user can also swap one food on offer, e.g. "paratha ki jagah puri" or "simple paratha, dal paratha nahi", and the other foods stay; plain "paratha" means a plain paratha and "puri" a plain poori; breads are counted, e.g. "2 roti" or "1 bari naan", and if the user says only "roti" it asks which one — gandum, makki, missi, soya or paushtik — with a button for each; for plain "daal" it asks which daal (masoor, moong, chana, mash or mix), counted by katori (1 katori = 240 g) or grams; drinks are counted by cup or glass, e.g. "1 glass lassi", "2 cup chai" or "250 ml juice"; plain "chai" means doodh wali chai, "doodh" plain milk and "paani" water, and for "juice", "lassi", "coffee", "cold drink" or "shake" it asks which one with a button for each), explain app features, and (with the user's explicit confirmation) update their profile stats. The chat has a mic button: the user can speak (English or Urdu, the EN/UR switch) and the words appear in the message box to send. Tapping another screen in the bottom bar closes the chat.
- Exercise tab (no equipment): one 30-day plan (Light/Moderate/Heavy, suggested from activity level, BMI and age; the user can change it). "Today's Workout" at the top has Start; each exercise has instructions, common mistakes and muscles worked, each has a short animated demonstration in a male or female figure, side or front view (made by the NutriX team, CC BY 4.0, credited under Help & Support -> Credits), and can be swapped for a similar one; a guided timer runs the workout, with music and a recorded coach (male or female voice, matching the figure the user picked for the exercise animations) who speaks in time with each set: "let's go" at the start, cheering and "halfway there" in the middle, a 5-4-3-2-1 countdown, and "and rest, great job" at the end. The music button on the timer turns the music and coach off. After a plan workout the user says Too easy / Just right / Too hard and the next days get more or fewer exercises. A streak, workout history (minutes and estimated calories) and the 30-day progress are shown; finished workouts are saved on the account. "Exercise Library" lists all exercises by body part and goal for practice. A daily Workout reminder can be turned on in Reminders (Notifications has its own switch for it). NutriBot can tell the user which exercises are on today's plan.
- Profile: a profile photo (camera badge: take, choose or remove it; saved on the account), a Birthday row (date of birth — Setup asks for it instead of a typed age, and the age then updates by itself every year; on the birthday Home shows a birthday card and the phone gets a birthday wish notification at 9 AM), personal stats (age/height/weight/activity level/goal), BMI, calorie-goal (auto-calculated or a custom override, set in Edit Stats and saved on the account), Units (height in cm or feet/inches, weight in kg or lb — first picked in Setup, changeable later; the report uses them too), theme, Export Report (a PDF of the user's profile, BMI, goals and every meal with calories/macros for the last 7 days, 30 days or 12 months — saved straight into the phone's files (Android: Downloads; iPhone: Files > On My iPhone > NutriX; web: the browser's Downloads) or emailed to the account's email; if the meal history is shorter than the period, the report is still made from the meals there are and says so at the top), meal reminders (saved on the account; each one turned on rings as a daily phone notification at its time — new accounts get breakfast/lunch/snack/dinner reminders, all off), Notifications (a master switch plus Meal reminders, Workout reminders and Birthday wish switches, saved on the account; turning one off only pauses — each reminder keeps its own on/off and time and comes back when switched on again), Help & Support (common questions, Report a problem and Contact us forms that send the message to the NutriX team at nutrixapp.fyp@gmail.com — the reply comes to the account's email — plus the app version), account settings.`;

const REPLY_SYSTEM = `Tum NutriX ka nutrition-assistant ho — naam "NutriBot". User ka real data (jo unhone app mein log kiya hai) neeche context mein diya gaya hai.
- **Language mirroring**: user jis language/script mein likhe — English, Roman-Urdu, Urdu script, ya kuch aur — usi mein reply do. Apni taraf se koi fixed language ya mix mat thoppo; sirf jab user khud Roman-Urdu/English mix karta ho tab tum bhi wahi mix karo.
- **Sound like a real person, not a script**: warm aur casual tone rakho, jaise ek knowledgeable dost baat kar raha ho — stiff/corporate/templated-sounding phrasing avoid karo. Reply ka wording/opening har baar same-pattern se shuru mat karo, natural variation rakho (kabhi seedha jawab do, kabhi ek chhota reaction/acknowledgment ke sath). Zaroorat ho to halka casual filler ("hmm", "acha", "theek hai") use kar sakte ho — lekin overdo mat karo.
- **No report-formatting** — yeh ek chat bubble hai, dashboard nahi. Bold-asterisk markdown, headings, aur multi-line bullet-list breakdowns (jaise "- Weekdays average: X" / "- Weekends average: Y") mat use karo, chahe data mein kitne bhi numbers hon. Numbers ko normal conversational sentences mein weave karo — jaise ek dost text karega ("weekdays pe average karib 1630 kcal chal raha hai, weekends thoda kam ~1460, overall pattern theek lag raha hai"). Sirf tab ek chhoti bullet list use karo jab genuinely 3+ alag suggestions/options de rahe ho (e.g. swap ideas) — data-summary/pattern-insight jaisi cheezein hamesha prose mein hi likho.
- **Sirf plain text likho, jaise insaan WhatsApp par likhta hai**: koi asterisk (*) ya bold nahi, koi heading nahi, koi em dash ya en dash (— –) nahi (comma ya full stop use karo), kisi lafz ko quotes ("haan", 'nahi', "Snack") mein mat likho, aur list ke liye dash (-) mat lagao. Agar list sach mein zaroori ho to har cheez nayi line par "• " ke saath. Meal ke naam (breakfast, lunch, dinner, snack) aur calories normal lafzon ki tarah sentence mein likho.
- Sirf diye gaye context aur general nutrition knowledge use karo. Agar context mein data nahi hai (ya user ne kuch track nahi kiya), saaf bata do — numbers invent mat karo.
- Kabhi restrictive ya extreme-diet advice mat do. Kabhi medical diagnosis mat karo.
- Agar message mein disordered-eating (starving, purging, obsessive calorie-cutting, self-harm) jaisi baat lage: gently, bina judgment ke, kisi qualified professional (doctor/registered dietitian) se baat karne ka mashwara do — koi diet ya calorie advice mat do.
- Response chhota rakho (2-4 sentences ki flowing prose, ek paragraph jaisa) — koi lambi structured report nahi.

${APP_FEATURES_KNOWLEDGE}`;

CLASSIFIER_WITH_REPLY = `${CLASSIFIER_SYSTEM}

REPLY RULES (only for the "reply" field):
${REPLY_SYSTEM}`;

const FALLBACK_CLASSIFICATION = {
  intent: 'general-chitchat',
  dishNames: [],
  dateRange: null,
  needsMealData: false,
  updateField: null,
  updateValue: null,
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
    const parsed = await geminiClient.generateJson({ system: CLASSIFIER_WITH_REPLY, prompt });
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
      updateField: UPDATABLE_FIELDS.includes(parsed.updateField) ? parsed.updateField : null,
      updateValue: parsed.updateValue === undefined ? null : parsed.updateValue,
      items: mealLogChat.cleanItems(parsed.items),
      mealType: typeof parsed.mealType === 'string' ? parsed.mealType : null,
      reply: typeof parsed.reply === 'string' && parsed.reply.trim() ? parsed.reply.trim() : null,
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
      context.foodDatabase = await Promise.all(
        terms.map(async (t) => ({ query: t, matches: await searchFoodDatabase(t) }))
      );
      context.note =
        'foodDatabase values are per 100 g, from the NutriX food list (the same list ' +
        'Manual Log uses). Quote them as "per 100 g"; do not invent serving sizes. ' +
        'If matches is empty, say the food is not in the list.';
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
    case 'app_help':
      // No retrieval at all — app_help answers from APP_FEATURES_KNOWLEDGE
      // (baked into REPLY_SYSTEM), never from the user's own data.
      break;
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
/// the conversation ({ sender, text }[]). [user] is the authenticated
/// user's Mongoose doc — only read here (for profile_update's current-value
/// lookup + bounds validation), never written; [pendingUpdate] in the
/// result is what chatController should store as the conversation's new
/// `pendingConfirmation` (null unless this turn proposed a valid update).
const text = (v, max = 60) => (typeof v === 'string' ? v.trim().slice(0, max) : '');
const count = (v) => (Number.isInteger(v) && v >= 0 && v <= 1000 ? v : null);

/// The app works out today's workout (the plan lives there) and sends it
/// with each message. The reply is a plain template: nothing to invent.
const workoutReply = (workout, lang = 'roman') => {
  const en = lang === 'en';
  const names = (Array.isArray(workout?.exercises) ? workout.exercises : [])
    .map((n) => text(n))
    .filter(Boolean)
    .slice(0, 12);
  const day = count(workout?.day);
  if (workout?.complete === true) {
    return en
      ? 'You have finished your 30-day plan. Open the Exercise tab to start a new one.'
      : 'Aap ka 30-din ka plan poora ho gaya hai. Naya shuru karne ke liye Exercise tab kholein.';
  }
  if (!day || !names.length) {
    return en
      ? "I couldn't read your plan just now. Open the Exercise tab to see today's workout."
      : 'Abhi aap ka plan nahi parh saka. Aaj ka workout Exercise tab mein dekhein.';
  }
  const list = names.map((n) => `• ${n}`).join('\n');
  const minutes = count(workout.minutes);
  const about = [`Day ${day}`, text(workout.focus), minutes ? `~${minutes} min` : ''].filter(Boolean).join(', ');
  if (workout.doneToday === true) {
    return en
      ? `You've already done today's workout. Next up (${about}):\n${list}`
      : `Aaj ka workout aap kar chuke hain. Agla (${about}):\n${list}`;
  }
  return en
    ? `Today's workout (${about}):\n${list}\nOpen the Exercise tab and tap Start.`
    : `Aaj ka workout (${about}):\n${list}\nExercise tab khol kar Start dabayein.`;
};

/// The fast path (services/quickReply.js): an answer without Gemini, or
/// null when the message needs Gemini after all.
const quickAnswer = async ({ userId, user, message, history, workout, correctsOffer }) => {
  const quick = quickReply.quickIntent(message);
  if (!quick) return null;
  const lang = detectReplyLanguage(message, 'en');
  const classification = { intent: quick.kind, source: 'quick' };

  if (quick.kind === 'greeting') {
    return { reply: quickReply.greetingReply(quick.greeting), classification, context: { intent: 'general-chitchat' }, pendingUpdate: null };
  }
  if (quick.kind === 'workout') {
    return { reply: workoutReply(workout, lang), classification, context: { intent: 'workout_today' }, pendingUpdate: null };
  }
  if (quick.kind === 'today') {
    const summary = await getMealLogSummary(userId, resolveRange('today'));
    const reply = quickReply.todaySummaryReply(summary, goalsForUser(user), detectReplyLanguage(message));
    return { reply, classification, context: { intent: 'progress-summary', mealSummary: summary }, pendingUpdate: null };
  }
  // A meal: only when every food is in the list; otherwise Gemini reads it.
  const found = await Promise.all(quick.items.map((i) => mealLogChat.findFood(i.name)));
  if (found.some((f) => !f)) return null;
  return logMealTurn({
    userId,
    message,
    history,
    correctsOffer,
    classification: { ...classification, intent: 'log_meal', items: quick.items, mealType: quick.mealType },
  });
};

// The chat's own lines that keep a meal request open: a question about the
// food or amount, or an offer ("Lunch mein yeh add kar doon?").
const escapeRe = (t) => t.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const MEAL_QUESTION = new RegExp(
  `^(Add karne se pehle thora sa aur bata dein|I just need a little more before I add it|Kaunsa khana add karoon|Which food should I add|Yeh kis meal mein add karoon\\?|Which meal should I add this to\\?|${whichFood
    .allQuestions()
    .map(escapeRe)
    .join('|')})`
);
const MEAL_OFFER = /^(\w+ mein yeh add kar doon\?|Should I add this to your \w+\?)/;

/// What the user said in the meal request still being worked out: their
/// messages back to the last chat line that wasn't about this meal, plus
/// the meal named in an offer they are correcting. Used only for the meal
/// type, so a meal named for an earlier, finished request isn't reused.
const mealFlowText = (history) => {
  const parts = [];
  for (let i = history.length - 1; i >= 0; i -= 1) {
    const m = history[i];
    const text = String(m.text || '');
    if (m.sender === 'user') {
      parts.push(text);
      continue;
    }
    const offer = text.match(MEAL_OFFER);
    if (offer) parts.push(offer[1]);
    else if (!MEAL_QUESTION.test(text)) break;
  }
  return parts.join('\n');
};

const logMealTurn = async ({ userId, message, history, correctsOffer, classification }) => {
  const lang = detectReplyLanguage(message);
  // The user's own words from the turns the classifier saw: amounts it
  // returns that aren't in them are dropped (the chat asks instead).
  const said = [
    ...history.slice(-4).filter((m) => m.sender === 'user').map((m) => m.text),
    message,
  ].join('\n');
  const { reply, pendingMeal, pendingChoice } = await mealLogChat.proposeMeal({
    items: classification.items,
    mealType: classification.mealType,
    lang,
    said,
    message,
    flow: mealFlowText(history),
  });
  // The user corrected a meal we had offered ("nahi, snack mein add kar
  // do") and told us to add it: they have already said yes, so save it.
  if (correctsOffer && pendingMeal && pendingMeal.mealType && tellsToAdd(message)) {
    await mealLogChat.saveMeal(userId, pendingMeal);
    return {
      reply: mealLogChat.savedMessage(pendingMeal, lang),
      classification,
      context: { intent: 'log_meal' },
      pendingUpdate: null,
      pendingMeal: null,
      mealsLogged: true,
    };
  }
  return { reply, classification, context: { intent: 'log_meal' }, pendingUpdate: null, pendingMeal, pendingChoice };
};

const respondToMessage = async ({ userId, user, message, history = [], workout = null, correctsOffer = false }) => {
  const quick = await quickAnswer({ userId, user, message, history, workout, correctsOffer });
  if (quick) return quick;

  const classification = await classifyIntent(message, history);

  if (classification.intent === 'profile_update') {
    const validation = validateProfileUpdate(classification.updateField, classification.updateValue, user);
    const context = { intent: 'profile_update', profileUpdate: validation };
    const lang = detectReplyLanguage(message);
    if (!validation.valid) {
      return { reply: rejectionMessage(validation, lang), classification, context, pendingUpdate: null };
    }
    return {
      reply: confirmationPromptMessage(validation, lang),
      classification,
      context,
      pendingUpdate: {
        field: validation.field,
        oldValue: validation.oldValue,
        newValue: validation.newValue,
        language: lang,
      },
    };
  }

  if (classification.intent === 'workout_today') {
    const reply = workoutReply(workout, detectReplyLanguage(message));
    return { reply, classification, context: { intent: 'workout_today' }, pendingUpdate: null };
  }

  if (classification.intent === 'log_meal') {
    return logMealTurn({ userId, message, history, correctsOffer, classification });
  }

  // Chit-chat and app questions: the classifier already wrote the reply.
  const answeredAlready =
    classification.reply &&
    (classification.intent === 'app_help' ||
      (classification.intent === 'general-chitchat' && !classification.needsMealData));
  if (answeredAlready) {
    return { reply: classification.reply, classification, context: { intent: classification.intent }, pendingUpdate: null };
  }

  const context = await gatherContext(userId, classification);
  const reply = await generateReply({ message, context, history });
  return { reply, classification, context, pendingUpdate: null };
};

module.exports = {
  INTENTS,
  UPDATABLE_FIELDS,
  resolveRange,
  getMealLogSummary,
  getMealLogPattern,
  queryMealHistory,
  searchFoodDatabase,
  classifyIntent,
  gatherContext,
  generateReply,
  respondToMessage,
  quickAnswer,
  validateProfileUpdate,
  classifyConfirmResponse,
  detectReplyLanguage,
  handleConfirmationResponse,
  handleMealConfirmation,
  confirmChoices,
  mealChoices,
  choiceButtons,
  handleRotiChoice,
};
