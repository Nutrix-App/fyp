const mongoose = require('mongoose');

const mealLogSchema = new mongoose.Schema(
  {
    user: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    dishName: { type: String, required: true },
    imageUrl: { type: String, required: true },

    weightGrams: { type: Number, required: true },
    estimationMethod: {
      type: String,
      enum: ['plate_calibrated', 'estimated'],
      required: true,
    },

    mealType: {
      type: String,
      enum: ['breakfast', 'lunch', 'dinner', 'snack'],
      required: true,
    },

    calories: { type: Number, required: true },
    carbs: { type: Number, default: 0 },
    protein: { type: Number, default: 0 },
    fats: { type: Number, default: 0 },

    loggedAt: { type: Date, default: Date.now },
  },
  { timestamps: true }
);

module.exports = mongoose.model('MealLog', mealLogSchema);
