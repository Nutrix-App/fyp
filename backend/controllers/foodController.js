const ManualFood = require('../models/ManualFood');
const { searchManualFoods } = require('../utils/foodSearch');

const MAX_RESULTS = 30;

const toResponse = (food) => ({
  id: food._id,
  dishName: food.dishName,
  urduName: food.urduName,
  // per 100 g
  calories: food.calories,
  carbs: food.carbs,
  protein: food.protein,
  fats: food.fats,
  // One of the 46 photo dishes (reference_data.py key), or null.
  nutrixKey: food.nutrixKey ?? null,
  source: food.matchedDataset ?? null,
  matchType: food.matchType ?? null,
});

// @route GET /api/foods/search?q=
// Searches dish_name and standard_urdu_name (Roman Urdu), ignoring case.
// Each food is one document, so a photo dish (nutrixKey) appears once.
// An empty query lists the 46 photo dishes.
const searchFoods = async (req, res) => {
  const q = (req.query.q || '').trim();

  if (!q) {
    const photoDishes = await ManualFood.find({ nutrixKey: { $ne: null } })
      .sort({ urduName: 1 })
      .lean();
    return res.json({ foods: photoDishes.map(toResponse) });
  }

  const foods = await searchManualFoods(q, { limit: MAX_RESULTS });
  res.json({ foods: foods.map(toResponse) });
};

module.exports = { searchFoods };
