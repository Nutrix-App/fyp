/// Height / weight units the user picks in Setup (changeable later from
/// Profile -> Units). Saved on the account (`heightUnit` / `weightUnit`);
/// the numbers themselves always stay in cm and kg — units only change how
/// they are shown and typed.
library;

const double cmPerInch = 2.54;
const double kgPerLb = 0.45359237;

enum HeightUnit {
  cm('cm', 'cm'),
  ftIn('ftin', 'ft/in');

  const HeightUnit(this.apiValue, this.label);

  /// The value the backend stores.
  final String apiValue;
  final String label;

  static HeightUnit fromApi(String? value) => value == 'ftin' ? HeightUnit.ftIn : HeightUnit.cm;
}

enum WeightUnit {
  kg('kg', 'kg'),
  lb('lb', 'lb');

  const WeightUnit(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static WeightUnit fromApi(String? value) => value == 'lb' ? WeightUnit.lb : WeightUnit.kg;
}

/// 168 cm -> (5, 6). Rounds to the nearest inch, so 12" becomes the next foot.
(int feet, int inches) cmToFeetInches(double cm) {
  final totalInches = (cm / cmPerInch).round();
  return (totalInches ~/ 12, totalInches % 12);
}

/// 168 -> "168 cm", or in feet/inches -> `5' 6"`.
String formatHeight(double cm, HeightUnit unit) {
  if (unit == HeightUnit.cm) return '${cm.round()} cm';
  final (feet, inches) = cmToFeetInches(cm);
  return "$feet' $inches\"";
}

/// The weight number alone, in the chosen unit, one decimal at most:
/// 65 -> "65", in pounds -> "143.3".
String weightNumber(double kg, WeightUnit unit) {
  final value = unit == WeightUnit.kg ? kg : kg / kgPerLb;
  final rounded = (value * 10).round() / 10;
  return rounded % 1 == 0 ? rounded.round().toString() : rounded.toStringAsFixed(1);
}

/// 65 -> "65 kg", or in pounds -> "143.3 lb".
String formatWeight(double kg, WeightUnit unit) => '${weightNumber(kg, unit)} ${unit.label}';
