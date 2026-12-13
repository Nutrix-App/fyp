const mongoose = require('mongoose');

// One food the user can log by hand (Manual Log). Imported, unchanged, from
// final_consolidated_dataset.xlsx by scripts/import_manual_foods.js — one
// document per spreadsheet row (2,488), values per 100 g, copied exactly
// (never rounded or "fixed"). Column -> field:
//   dish_name -> dishName, standard_urdu_name -> urduName (Roman Urdu),
//   calories / carbs / protein / fats -> same, matched_dataset (the source;
//   empty in 1,322 rows) -> matchedDataset, matched_excel_row ->
//   matchedExcelRow, nutrix_key -> nutrixKey, match_type -> matchType,
//   reference_item -> referenceItem, notes -> notes.
// A row with a nutrixKey is one of the 46 photo dishes (same values as
// NutriX_Dish_Data_Final.csv); the app asks its portion question for it.
const manualFoodSchema = new mongoose.Schema(
  {
    dishName: { type: String, required: true, unique: true },
    urduName: { type: String, required: true },
    calories: { type: Number, required: true },
    carbs: { type: Number, required: true },
    protein: { type: Number, required: true },
    fats: { type: Number, required: true },
    matchedDataset: { type: String, default: null },
    matchedExcelRow: { type: Number, default: null },
    nutrixKey: { type: String, default: null, index: true },
    matchType: { type: String, enum: ['Exact', 'Close', 'Proxy', null], default: null },
    referenceItem: { type: String, default: null },
    notes: { type: String, default: null },
  }
  // No timestamps: a re-import then reports only rows whose values changed.
);

module.exports = mongoose.model('ManualFood', manualFoodSchema);
