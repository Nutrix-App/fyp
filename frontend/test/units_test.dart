import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/utils/units.dart';

void main() {
  test('unit values round-trip with the backend, unknown values fall back to cm/kg', () {
    expect(HeightUnit.fromApi('ftin'), HeightUnit.ftIn);
    expect(HeightUnit.fromApi('cm'), HeightUnit.cm);
    expect(HeightUnit.fromApi(null), HeightUnit.cm);
    expect(HeightUnit.fromApi('inches'), HeightUnit.cm);
    expect(WeightUnit.fromApi('lb'), WeightUnit.lb);
    expect(WeightUnit.fromApi(null), WeightUnit.kg);
    expect(HeightUnit.ftIn.apiValue, 'ftin');
    expect(WeightUnit.lb.apiValue, 'lb');
  });

  test('cmToFeetInches rounds to the nearest inch and carries 12" into a foot', () {
    expect(cmToFeetInches(168), (5, 6));
    expect(cmToFeetInches(175), (5, 9));
    expect(cmToFeetInches(182.5), (6, 0)); // 71.85" -> 72" = 6' 0"
  });

  test('formatHeight', () {
    expect(formatHeight(168.4, HeightUnit.cm), '168 cm');
    expect(formatHeight(168, HeightUnit.ftIn), "5' 6\"");
  });

  test('weightNumber / formatWeight keep at most one decimal', () {
    expect(weightNumber(65, WeightUnit.kg), '65');
    expect(weightNumber(65.25, WeightUnit.kg), '65.3');
    expect(weightNumber(65, WeightUnit.lb), '143.3');
    expect(formatWeight(65, WeightUnit.kg), '65 kg');
    expect(formatWeight(65, WeightUnit.lb), '143.3 lb');
  });
}
