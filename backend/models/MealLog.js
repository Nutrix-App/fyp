const mongoose = require('mongoose');

// One answer to a dish's portion question (Confirm & Log): `amount` of
// `unit`, and the grams it came to.
const portionAnswerSchema = new mongoose.Schema(
  {
    unit: { type: String, enum: ['piece', 'katori', 'plate', 'chamach', 'cup', 'glass'], required: true },
    amount: { type: Number, required: true, min: 0 },
    grams: { type: Number, required: true, min: 0 },
    // Bread counted by piece (roti, naan, paratha...): the size of one piece.
    // Drink by cup or glass: the size of the cup or glass.
    size: { type: String, enum: ['small', 'medium', 'large'] },
  },
  { _id: false }
);

// A logged meal — created from ml_service's /analyze result (real pipeline,
// once wired) or a dummy/local AnalysisResult (current Confirm & Log
// behavior, pre-/analyze-wiring). Nutrition values (calories/protein/
// carbs/fats) are a PERMANENT SNAPSHOT at log time — never recomputed from
// reference_data.py on read, so a later change to reference data doesn't
// retroactively alter past logs.
const mealLogSchema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
    dishName: { type: String, required: true, trim: true },

    // ml_service's classification confidence (0-100) and portion-estimation
    // internals — kept for accuracy analysis in the FYP report, not used
    // in any calculation here.
    confidence: { type: Number, default: null },
    // The photo's portion tier. Manual logs have none.
    portionSize: {
      type: String,
      enum: ['small', 'medium', 'large'],
      required: function () {
        return this.entryMethod !== 'manual';
      },
    },
    foodRatio: { type: Number, default: null },
    plateDetected: { type: Boolean, default: null },

    estimatedGrams: { type: Number, required: true },
    calories: { type: Number, required: true },
    protein: { type: Number, default: 0 },
    carbs: { type: Number, default: 0 },
    fats: { type: Number, default: 0 },

    // Not in the original spec list, but required by the already-built
    // Confirm & Log UI (meal-type chips) and the Home Dashboard's
    // per-meal-type cards (Breakfast/Lunch/Dinner/Snack) — without it
    // there'd be no way to group logged meals for the dashboard.
    mealType: {
      type: String,
      enum: ['breakfast', 'lunch', 'dinner', 'snack'],
      required: true,
    },

    imageUrl: { type: String, default: null },

    // True once a user corrects the dish/portion after the fact (PATCH
    // /api/meals/:id) — distinguishes "as the model predicted" logs from
    // manually-corrected ones.
    isManuallyAdjusted: { type: Boolean, default: false },

    // The portion question asked for the dish (pieces / katori-or-plate /
    // chamach): what the photo suggested and what the user confirmed — kept
    // so the FYP report can compare them. Optional: meals logged before
    // this existed (and manual / barcode logs) don't have them.
    portionType: { type: String, enum: ['pieces', 'katori', 'chamach', 'drink'] },
    suggestedPortion: { type: portionAnswerSchema },
    confirmedPortion: { type: portionAnswerSchema },

    // How the meal was logged: from a photo (Log -> Analyzing -> Confirm &
    // Log) or by hand (Manual Log search). Meals logged before this field
    // existed are photo meals.
    entryMethod: { type: String, enum: ['photo', 'manual'], default: 'photo' },
    // The ManualFood the user picked (manual logs only; null for photo
    // meals and for barcode foods, which are not in the food list).
    foodId: { type: mongoose.Schema.Types.ObjectId, ref: 'ManualFood', default: null },

    loggedAt: { type: Date, default: Date.now, index: true },
  },
  { timestamps: true }
);

// Every read here is "this user's meals in some date range" — this is the
// query shape GET /api/meals actually runs.
mealLogSchema.index({ userId: 1, loggedAt: 1 });

module.exports = mongoose.model('MealLog', mealLogSchema);
