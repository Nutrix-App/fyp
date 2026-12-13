const ManualFood = require('../models/ManualFood');

// Search over the 2,488-food list (ManualFood), shared by Manual Log
// (GET /api/foods/search) and NutriBot's food lookup.

const escapeRegex = (text) => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

// Lower = better: a name equal to the query, then starting with it, then a
// word starting with it, then containing it anywhere.
const matchRank = (name, q) => {
  const lower = name.toLowerCase();
  if (lower === q) return 0;
  if (lower.startsWith(q)) return 1;
  if (new RegExp(`\\b${escapeRegex(q)}`).test(lower)) return 2;
  return 3;
};

const rankFoods = (foods, q, limit) =>
  foods
    .map((food) => ({
      food,
      rank: Math.min(matchRank(food.dishName, q), matchRank(food.urduName, q)),
    }))
    .sort(
      (a, b) =>
        a.rank - b.rank ||
        // a photo dish before a plain food at the same rank
        (a.food.nutrixKey ? 0 : 1) - (b.food.nutrixKey ? 0 : 1) ||
        a.food.urduName.length - b.food.urduName.length ||
        a.food.urduName.localeCompare(b.food.urduName)
    )
    .slice(0, limit)
    .map(({ food }) => food);

const anyName = (re) => ({ $or: [{ dishName: re }, { urduName: re }] });

/// Searches dish_name and standard_urdu_name (Roman Urdu), ignoring case.
/// Returns lean ManualFood documents, best match first, at most [limit].
/// With [allWords], a query with no phrase match falls back to foods whose
/// names contain every word ("jamun gulab" -> Gulab Jamun).
const searchManualFoods = async (query, { limit = 30, allWords = false } = {}) => {
  const q = String(query || '').trim();
  if (!q) return [];

  let foods = await ManualFood.find(anyName(new RegExp(escapeRegex(q), 'i'))).lean();

  const words = q.split(/\s+/).filter(Boolean);
  if (!foods.length && allWords && words.length > 1) {
    foods = await ManualFood.find({
      $and: words.map((w) => anyName(new RegExp(escapeRegex(w), 'i'))),
    }).lean();
  }

  return rankFoods(foods, q.toLowerCase(), limit);
};

module.exports = { searchManualFoods };
