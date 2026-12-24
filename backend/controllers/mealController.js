const mongoose = require('mongoose');
const MealLog = require('../models/MealLog');
const { todayInPkt, pktDayRange, pktLastNDaysRange } = require('../utils/pktDate');
const { forwardToMlService } = require('../services/mlServiceClient');

const portionAnswerResponse = (answer) =>
  answer
    ? { unit: answer.unit, amount: answer.amount, grams: answer.grams, ...(answer.size ? { size: answer.size } : {}) }
    : null;

// Explicit field list (same pattern as userController.js's getMe/
// updateSetup) — `id` not `_id`, no `__v`, no internal fields.
const toResponse = (meal) => ({
  id: meal._id,
  dishName: meal.dishName,
  confidence: meal.confidence,
  portionSize: meal.portionSize,
  foodRatio: meal.foodRatio,
  plateDetected: meal.plateDetected,
  estimatedGrams: meal.estimatedGrams,
  calories: meal.calories,
  protein: meal.protein,
  carbs: meal.carbs,
  fats: meal.fats,
  mealType: meal.mealType,
  imageUrl: meal.imageUrl,
  isManuallyAdjusted: meal.isManuallyAdjusted,
  // null for meals logged before the portion question existed.
  portionType: meal.portionType ?? null,
  suggestedPortion: portionAnswerResponse(meal.suggestedPortion),
  confirmedPortion: portionAnswerResponse(meal.confirmedPortion),
  // 'photo' for meals logged before entryMethod existed.
  entryMethod: meal.entryMethod ?? 'photo',
  foodId: meal.foodId ?? null,
  loggedAt: meal.loggedAt,
});

// @route POST /api/meals
const logMeal = async (req, res) => {
  const {
    dishName,
    portionSize,
    estimatedGrams,
    calories,
    protein,
    carbs,
    fats,
    confidence,
    foodRatio,
    plateDetected,
    mealType,
    imageUrl,
    isManuallyAdjusted,
    portionType,
    suggestedPortion,
    confirmedPortion,
    entryMethod,
    foodId,
  } = req.body;

  const meal = await MealLog.create({
    userId: req.user._id,
    dishName,
    portionSize,
    estimatedGrams,
    calories,
    protein,
    carbs,
    fats,
    confidence,
    foodRatio,
    plateDetected,
    mealType,
    imageUrl,
    isManuallyAdjusted,
    portionType,
    suggestedPortion,
    confirmedPortion,
    entryMethod,
    foodId,
  });

  res.status(201).json({ meal: toResponse(meal) });
};

// @route GET /api/meals?date=YYYY-MM-DD
// Defaults to today in PKT (Pakistan Standard Time, fixed UTC+5) when
// `date` is omitted — see backend/utils/pktDate.js for why this can't just
// use the server's own local/UTC "today".
const getMeals = async (req, res) => {
  const dateStr = typeof req.query.date === 'string' ? req.query.date : todayInPkt();

  let range;
  try {
    range = pktDayRange(dateStr);
  } catch (err) {
    return res.status(400).json({ message: 'date must be in YYYY-MM-DD format' });
  }

  const meals = await MealLog.find({
    userId: req.user._id,
    loggedAt: { $gte: range.start, $lt: range.end },
  }).sort({ loggedAt: 1 });

  const totals = meals.reduce(
    (acc, meal) => ({
      calories: acc.calories + meal.calories,
      protein: acc.protein + meal.protein,
      carbs: acc.carbs + meal.carbs,
      fats: acc.fats + meal.fats,
    }),
    { calories: 0, protein: 0, carbs: 0, fats: 0 }
  );

  res.status(200).json({ meals: meals.map(toResponse), totals });
};

// @route GET /api/meals/history?days=7
// Flat list of every meal logged in the last N PKT calendar days
// (default 7), oldest first — the History screen groups these into
// per-day totals and a recent-logs feed itself, same way Home groups
// GET /api/meals's flat list into per-meal-type cards.
const getMealsHistory = async (req, res) => {
  const days = req.query.days !== undefined ? parseInt(req.query.days, 10) : 7;

  const range = pktLastNDaysRange(days);

  const meals = await MealLog.find({
    userId: req.user._id,
    loggedAt: { $gte: range.start, $lt: range.end },
  }).sort({ loggedAt: 1 });

  res.status(200).json({ meals: meals.map(toResponse) });
};

// A malformed :id would otherwise throw a Mongoose CastError (-> 500) from
// findById — treat it the same as "not found" instead, consistent with
// the ownership-check responses below never distinguishing "doesn't
// exist" from "not yours".
const findOwnedMeal = async (id, userId) => {
  if (!mongoose.isValidObjectId(id)) return null;
  const meal = await MealLog.findById(id);
  if (!meal || meal.userId.toString() !== userId.toString()) return null;
  return meal;
};

// @route DELETE /api/meals/:id
const deleteMeal = async (req, res) => {
  const meal = await findOwnedMeal(req.params.id, req.user._id);
  if (!meal) {
    // 404, not 403 — a meal belonging to someone else must look
    // identical to one that doesn't exist, so IDs aren't enumerable.
    return res.status(404).json({ message: 'Meal not found' });
  }

  await meal.deleteOne();
  res.status(200).json({ message: 'Meal deleted successfully' });
};

// @route PATCH /api/meals/:id
// For correcting a misclassified dish or wrong portion after the fact.
// Node can't recompute macros itself (that logic lives in ml_service's
// reference_data.py, which this backend doesn't call directly) — the
// client is expected to recalculate locally (mirroring
// recalculateForDish() in analysis_result.dart, the same way the
// Confirm & Log screen's manual dish-correction already works) and send
// the corrected values here. This endpoint just persists what it's given.
const updateMeal = async (req, res) => {
  const meal = await findOwnedMeal(req.params.id, req.user._id);
  if (!meal) {
    return res.status(404).json({ message: 'Meal not found' });
  }

  const { dishName, portionSize, estimatedGrams, calories, protein, carbs, fats, mealType, imageUrl } =
    req.body;

  if (dishName !== undefined) meal.dishName = dishName;
  if (portionSize !== undefined) meal.portionSize = portionSize;
  if (estimatedGrams !== undefined) meal.estimatedGrams = estimatedGrams;
  if (calories !== undefined) meal.calories = calories;
  if (protein !== undefined) meal.protein = protein;
  if (carbs !== undefined) meal.carbs = carbs;
  if (fats !== undefined) meal.fats = fats;
  if (mealType !== undefined) meal.mealType = mealType;
  if (imageUrl !== undefined) meal.imageUrl = imageUrl;
  meal.isManuallyAdjusted = true;

  await meal.save();
  res.status(200).json({ meal: toResponse(meal) });
};

// @route POST /api/meals/analyze   multipart/form-data, field "photo"
// Node-proxied path to ml_service's real POST /analyze — added so a JWT
// auth check + rate-limit (see routes/mealRoutes.js) can sit in front of
// it, since ml_service itself has no auth of its own. This does NOT
// replace the app's existing direct Flutter -> ml_service call (see
// CLAUDE.md's "Camera/Log Flow -> ml_service Connect" section) — both
// paths exist; which one the app actually uses is a Flutter-side choice.
// ml_service's response (success or its own HTTPException error shape)
// is forwarded to the client exactly as received — no transformation,
// and ml_service's own inference/classification/nutrition logic is
// untouched by this proxy.
const analyzePhoto = async (req, res) => {
  if (!req.file) {
    return res.status(400).json({ message: 'photo is required' });
  }

  let result;
  try {
    result = await forwardToMlService({
      buffer: req.file.buffer,
      mimetype: req.file.mimetype,
      filename: req.file.originalname,
    });
  } catch (err) {
    if (err.code === 'ML_SERVICE_UNAVAILABLE') {
      return res.status(503).json({
        message: 'Could not reach the analysis service. Please try again in a moment.',
      });
    }
    throw err;
  }

  res.status(result.status).json(result.body);
};

module.exports = { logMeal, getMeals, getMealsHistory, deleteMeal, updateMeal, analyzePhoto };
