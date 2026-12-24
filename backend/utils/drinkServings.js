// Drinks by cup or glass: "1 glass lassi", "2 cup chai", "1 bara glass juice".
// The food list has per-100 g values only. A cup and a glass are both 250 ml
// (Pakistan Dietary Guidelines), and grams come from ml with USDA weights:
// sources in data/drinkServings.json.
const data = require('../data/drinkServings.json');

const round1 = (n) => Math.round(n * 10) / 10;

/// { container, gramsPerMl, small, medium, large } for a drink in the list
/// (small / medium / large = grams of one cup or glass of that size), else null.
const servingsFor = (food) => {
  const entry = food && data.foods[food.dishName];
  if (!entry) return null;
  const gramsPerMl = data.weights[entry.weight].gramsPerFlOz / data.mlPerFlOz;
  const sizes = {};
  for (const [size, ml] of Object.entries(data.sizesMl)) sizes[size] = Math.round(ml * gramsPerMl);
  return { container: entry.container, gramsPerMl: Math.round(gramsPerMl * 10000) / 10000, ...sizes };
};

/// Grams in [ml] of a drink (its own weight per ml).
const gramsForMl = (servings, ml) => round1(ml * servings.gramsPerMl);

module.exports = { servingsFor, gramsForMl, SIZES_ML: data.sizesMl };
