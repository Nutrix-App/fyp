const mongoose = require('mongoose');

// Reference table for the 10 target dish classes.
// Macro values default to 0 until researched (see CLAUDE.md Open Items).
const foodNutritionSchema = new mongoose.Schema(
  {
    dishName: {
      type: String,
      required: true,
      unique: true,
      enum: [
        'Bhutta (Boiled Corn)',
        'Aloo Gobi',
        'Aloo Mutter',
        'Chicken Biryani',
        'Chicken Wings',
        'Chicken Roast',
        'Gajar Ka Halwa',
        'Bhindi',
        'Mutton Chops',
        'Gulab Jamun',
      ],
    },
    caloriesPer100g: { type: Number, required: true },
    carbsPer100g: { type: Number, default: 0 },
    proteinPer100g: { type: Number, default: 0 },
    fatsPer100g: { type: Number, default: 0 },
  },
  { timestamps: true }
);

module.exports = mongoose.model('FoodNutrition', foodNutritionSchema);
