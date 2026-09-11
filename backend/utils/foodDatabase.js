// TODO: replace with a real FoodDatabase query when the nutrition dataset
// is integrated (Phase 5). This is a small hardcoded stand-in so the
// chat's "look up a dish's calories" intent has something to answer with.
// Values are per standard serving, rough research-backed estimates
// (Pakistani/South-Asian sources) — NOT authoritative, same disclosed
// limitation as ml_service/config/reference_data.py.
const FOOD_DATABASE = [
  { name: 'Chicken Biryani', servingG: 300, calories: 495, protein: 27, carbs: 60, fats: 18 },
  { name: 'Chicken Karahi', servingG: 250, calories: 400, protein: 35, carbs: 8, fats: 26 },
  { name: 'Chicken Roast', servingG: 200, calories: 474, protein: 54, carbs: 0, fats: 27 },
  { name: 'Chicken Wings', servingG: 180, calories: 522, protein: 48, carbs: 0, fats: 35 },
  { name: 'Mutton Chops', servingG: 150, calories: 420, protein: 38, carbs: 5, fats: 28 },
  { name: 'Nihari', servingG: 300, calories: 540, protein: 30, carbs: 18, fats: 38 },
  { name: 'Haleem', servingG: 300, calories: 390, protein: 22, carbs: 40, fats: 15 },
  { name: 'Daal Chawal', servingG: 350, calories: 430, protein: 14, carbs: 78, fats: 8 },
  { name: 'Aloo Gobi', servingG: 175, calories: 219, protein: 5, carbs: 26, fats: 11 },
  { name: 'Aloo Mutter', servingG: 175, calories: 193, protein: 7, carbs: 23, fats: 9 },
  { name: 'Bhindi', servingG: 150, calories: 195, protein: 4, carbs: 15, fats: 12 },
  { name: 'Bhutta (Boiled Corn)', servingG: 150, calories: 150, protein: 5, carbs: 32, fats: 2 },
  { name: 'Chapati', servingG: 40, calories: 120, protein: 3, carbs: 22, fats: 2 },
  { name: 'Naan', servingG: 90, calories: 280, protein: 8, carbs: 50, fats: 5 },
  { name: 'Plain Rice', servingG: 200, calories: 260, protein: 5, carbs: 56, fats: 1 },
  { name: 'Gulab Jamun', servingG: 65, calories: 208, protein: 3, carbs: 29, fats: 9 },
  { name: 'Gajar Ka Halwa', servingG: 100, calories: 270, protein: 4, carbs: 28, fats: 16 },
  { name: 'Kheer', servingG: 150, calories: 240, protein: 6, carbs: 38, fats: 7 },
  { name: 'Samosa', servingG: 60, calories: 175, protein: 4, carbs: 20, fats: 9 },
  { name: 'Chai (with milk & sugar)', servingG: 150, calories: 90, protein: 3, carbs: 12, fats: 3 },
];

/// Case-insensitive substring match on dish name. Returns up to [limit]
/// entries; [] when nothing matches.
const searchFoodDatabase = (query, limit = 5) => {
  const q = String(query || '').trim().toLowerCase();
  if (!q) return [];
  const tokens = q.split(/\s+/).filter(Boolean);
  const matches = FOOD_DATABASE.filter((food) => {
    const name = food.name.toLowerCase();
    return tokens.every((t) => name.includes(t)) || name.includes(q);
  });
  return matches.slice(0, limit);
};

module.exports = { FOOD_DATABASE, searchFoodDatabase };
