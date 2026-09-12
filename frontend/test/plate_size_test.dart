import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/utils/plate_size.dart';

void main() {
  // Biryani's real Swedish-Food-Agency tiers (reference_data.py):
  // small 150 / medium 300 / large 450.
  const small = 150, medium = 300, large = 450;

  PlateFit fitFor(int grams) =>
      plateFitForGrams(smallG: small, mediumG: medium, largeG: large, grams: grams);

  group('gramsForPlateSize', () {
    test('returns the matching tier for small/medium/large', () {
      expect(gramsForPlateSize(size: 'small', smallG: small, mediumG: medium, largeG: large), small);
      expect(gramsForPlateSize(size: 'medium', smallG: small, mediumG: medium, largeG: large), medium);
      expect(gramsForPlateSize(size: 'large', smallG: small, mediumG: medium, largeG: large), large);
    });

    test('an unrecognized size falls back to medium', () {
      expect(
        gramsForPlateSize(size: 'jumbo', smallG: small, mediumG: medium, largeG: large),
        medium,
      );
    });
  });

  group('plateFitForGrams', () {
    test('each tier weight classifies as its own size', () {
      expect(fitFor(small), PlateFit.small);
      expect(fitFor(medium), PlateFit.medium);
      expect(fitFor(large), PlateFit.large);
    });

    test('boundaries are the midpoints between adjacent tiers', () {
      // small/medium midpoint = (150+300)/2 = 225; medium/large midpoint =
      // (300+450)/2 = 375. The boundary itself lands on the HIGHER tier
      // (strict "<" comparisons), same rule as dummy_food_data.dart's
      // portionFitForGrams().
      expect(fitFor(224), PlateFit.small);
      expect(fitFor(225), PlateFit.medium);
      expect(fitFor(374), PlateFit.medium);
      expect(fitFor(375), PlateFit.large);
    });

    test('a value well within a tier classifies as that tier', () {
      expect(fitFor(200), PlateFit.small);
      expect(fitFor(310), PlateFit.medium);
      expect(fitFor(440), PlateFit.large);
    });

    test('exceeds-Large boundary is derived from the tier spacing, not hardcoded', () {
      // tierGap = large - medium = 150. extrapolated next tier = 450+150 =
      // 600. exceeds-boundary = midpoint(450, 600) = 525.
      expect(fitFor(525), PlateFit.large);
      expect(fitFor(526), PlateFit.exceedsLarge);
      expect(fitFor(700), PlateFit.exceedsLarge);
    });

    test('works for an unevenly-spaced set of tiers too (defensive)', () {
      // small=100, medium=175, large=300 (gap 125 vs 75 — not symmetric).
      // exceeds-boundary = large + gap/2 = 300 + 62.5 = 362.5.
      PlateFit fit(int g) => plateFitForGrams(smallG: 100, mediumG: 175, largeG: 300, grams: g);
      expect(fit(300), PlateFit.large);
      expect(fit(362), PlateFit.large);
      expect(fit(363), PlateFit.exceedsLarge);
    });
  });

  group('plateSizes / plateSizeLabels', () {
    test('covers exactly small/medium/large with matching labels', () {
      expect(plateSizes, ['small', 'medium', 'large']);
      expect(plateSizeLabels['small'], 'Small');
      expect(plateSizeLabels['medium'], 'Medium');
      expect(plateSizeLabels['large'], 'Large');
    });
  });
}
