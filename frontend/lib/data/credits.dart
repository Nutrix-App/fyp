import 'exercise_motion.dart';

/// Where NutriX's food data comes from, with the credit each licence asks
/// for. Shown in Help & Support > Credits. Keep it in step with the data the
/// app really uses (see CLAUDE.md, "FYP Report Mein Kya Likhna Hai").
const dataSourcesCreditsText = '''
## Data sources
Calories and nutrients in NutriX are estimates based on published food composition data. We thank the people and organisations who make this data available.

- **Open Food Facts** (seekh kebab values, from its pack label): Data from Open Food Facts, openfoodfacts.org, made available under the Open Database License (ODbL).
- **USDA FoodData Central**: U.S. Department of Agriculture, Agricultural Research Service. FoodData Central, fdc.nal.usda.gov. Public domain (CC0 1.0).
- **UK CoFID**: McCance and Widdowson's The Composition of Foods Integrated Dataset 2021, Public Health England. Contains public sector information licensed under the Open Government Licence v3.0.
- **Indian Food Composition Tables 2017** (IFCT 2017), National Institute of Nutrition, Hyderabad.
- **Pakistani dish studies**: Khan et al. (2019), Progress in Nutrition 21(2); Bibi et al. (2024), Sarhad Journal of Agriculture 40(4).
- **Cup and glass sizes**: Pakistan Dietary Guidelines for Better Nutrition (2018), Government of Pakistan and FAO.
- Some packaged sweets use the values printed on their pack labels.
''';

/// The whole Credits page: data sources, then the exercise animations.
const creditsText = '$dataSourcesCreditsText\n$exerciseMotionCreditsText';
