const ManualFood = require('../models/ManualFood');
const { searchManualFoods, categorizedFoods, foodsInCategory } = require('../utils/foodSearch');
const { DISPLAY_ORDER, nameOf } = require('../utils/foodCategories');
const { piecesFor } = require('../utils/breadPieces');
const { servingsFor } = require('../utils/drinkServings');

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
  // A bread counted by piece: grams of one small / medium / large piece
  // ({ group, word, small, medium, large }), or null.
  pieces: piecesFor(food),
  servings: servingsFor(food),
});

// @route GET /api/foods/search?q=&category=
// Searches dish_name and standard_urdu_name (Roman Urdu), ignoring case.
// Each food is one document, so a photo dish (nutrixKey) appears once.
// An empty query lists the 46 photo dishes. With a category: every food of
// that category (photo dishes first), or only those matching q.
const searchFoods = async (req, res) => {
  const q = (req.query.q || '').trim();
  const { category } = req.query;

  if (category) {
    const foods = await foodsInCategory(category, q);
    return res.json({ foods: foods.map(toResponse) });
  }

  if (!q) {
    const photoDishes = await ManualFood.find({ nutrixKey: { $ne: null } })
      .sort({ urduName: 1 })
      .lean();
    return res.json({ foods: photoDishes.map(toResponse) });
  }

  const foods = await searchManualFoods(q, { limit: MAX_RESULTS });
  res.json({ foods: foods.map(toResponse) });
};

// @route GET /api/foods/categories
// The categories of Manual Log's "Browse by category" grid, in display order,
// with how many foods each holds (worked out from the foods' names: the xlsx
// has no category column, see utils/foodCategories.js).
const listCategories = async (req, res) => {
  const foods = await categorizedFoods();
  const counts = {};
  for (const f of foods) counts[f.category] = (counts[f.category] || 0) + 1;
  res.json({
    categories: DISPLAY_ORDER.map((key) => ({ key, name: nameOf(key), count: counts[key] || 0 })),
    photoDishCount: foods.filter((f) => f.nutrixKey).length,
    total: foods.length,
  });
};

module.exports = { searchFoods, listCategories };
