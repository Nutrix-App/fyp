/// Confirm & Log screen's analogue of `data/dummy_food_data.dart`'s
/// `portionFitForGrams()`/`PortionFit` — same midpoint-boundary algorithm,
/// but generalized to any three tier-grams rather than `DummyFood`'s own
/// 0.6x/1.6x/2.2x scheme. Confirm & Log uses the REAL per-dish
/// small/medium/large grams from `models/analysis_result.dart`'s
/// `dishReferenceData` (mirrors `ml_service/config/reference_data.py`'s
/// Swedish Food Agency 50%/100%/150% tiers) — deliberately NOT the dummy
/// Manual-Log scheme, which is a separate, still-unreconciled scheme (see
/// CLAUDE.md's Phase 5 Open Item). Extracting the algorithm here (instead
/// of duplicating it inline) is the "shared component" the two screens
/// have in common; a future Phase-5 unification could point
/// `dummy_food_data.dart` at this too.
library;

enum PlateFit { small, medium, large, exceedsLarge }

const plateSizes = <String>['small', 'medium', 'large'];
const plateSizeLabels = <String, String>{
  'small': 'Small',
  'medium': 'Medium',
  'large': 'Large',
};

/// The grams value for [size] out of the given tiers — 'small'/'large'
/// pass through, anything else (including 'medium') falls back to medium.
int gramsForPlateSize({
  required String size,
  required int smallG,
  required int mediumG,
  required int largeG,
}) => switch (size) {
  'small' => smallG,
  'large' => largeG,
  _ => mediumG,
};

/// Classifies [grams] against the small/medium/large tiers. Boundaries are
/// the midpoints between adjacent tiers (small/medium and medium/large) —
/// same rule `portionFitForGrams()` uses. The "exceeds Large" boundary is
/// **derived from the existing tiers, not a new hardcoded multiplier**:
/// the small->medium and medium->large gaps in the Swedish Food Agency
/// scheme are equal (0.5x the medium serving each), so extrapolating one
/// more evenly-spaced tier beyond Large (`large + (large - medium)`) and
/// taking ITS midpoint boundary with Large gives the "range = [previous-
/// tier-boundary, next-tier-boundary]" ceiling the task asked for, purely
/// from arithmetic on the real per-dish grams.
PlateFit plateFitForGrams({
  required int smallG,
  required int mediumG,
  required int largeG,
  required int grams,
}) {
  final smallMediumMid = (smallG + mediumG) / 2;
  final mediumLargeMid = (mediumG + largeG) / 2;
  final tierGap = largeG - mediumG;
  final extrapolatedNextTier = largeG + tierGap;
  final exceedsBoundary = (largeG + extrapolatedNextTier) / 2;

  if (grams > exceedsBoundary) return PlateFit.exceedsLarge;
  if (grams < smallMediumMid) return PlateFit.small;
  if (grams < mediumLargeMid) return PlateFit.medium;
  return PlateFit.large;
}
