const ManualFood = require('../models/ManualFood');

const MAX_RESULTS = 30;

const escapeRegex = (text) => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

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

// Lower = better: a name equal to the query, then starting with it, then a
// word starting with it, then containing it anywhere.
const matchRank = (name, q) => {
  const lower = name.toLowerCase();
  if (lower === q) return 0;
  if (lower.startsWith(q)) return 1;
  if (new RegExp(`\\b${escapeRegex(q)}`).test(lower)) return 2;
  return 3;
};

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

  const pattern = new RegExp(escapeRegex(q), 'i');
  const matches = await ManualFood.find({ $or: [{ dishName: pattern }, { urduName: pattern }] }).lean();

  const needle = q.toLowerCase();
  const ranked = matches
    .map((food) => ({
      food,
      rank: Math.min(matchRank(food.dishName, needle), matchRank(food.urduName, needle)),
    }))
    .sort(
      (a, b) =>
        a.rank - b.rank ||
        // a photo dish before a plain food at the same rank
        (a.food.nutrixKey ? 0 : 1) - (b.food.nutrixKey ? 0 : 1) ||
        a.food.urduName.length - b.food.urduName.length ||
        a.food.urduName.localeCompare(b.food.urduName)
    )
    .slice(0, MAX_RESULTS)
    .map(({ food }) => toResponse(food));

  res.json({ foods: ranked });
};

module.exports = { searchFoods };
