// Height / weight units the user picks (in Setup, changeable later from
// Profile). Stored on the User; the numbers themselves are always kept in
// cm and kg — units only change how they are shown.

const HEIGHT_UNITS = ['cm', 'ftin'];
const WEIGHT_UNITS = ['kg', 'lb'];

const CM_PER_INCH = 2.54;
const KG_PER_LB = 0.45359237;

const round1 = (n) => Math.round(n * 10) / 10;

/// 168 -> "168 cm", or with 'ftin' -> `5' 6" (168 cm)`.
const formatHeight = (cm, unit) => {
  if (cm == null) return '-';
  const metric = `${Math.round(cm)} cm`;
  if (unit !== 'ftin') return metric;
  const totalInches = Math.round(cm / CM_PER_INCH);
  const feet = Math.floor(totalInches / 12);
  const inches = totalInches - feet * 12;
  return `${feet}' ${inches}" (${metric})`;
};

/// 65 -> "65 kg", or with 'lb' -> "143.3 lb (65 kg)".
const formatWeight = (kg, unit) => {
  if (kg == null) return '-';
  const metric = `${round1(kg)} kg`;
  if (unit !== 'lb') return metric;
  return `${round1(kg / KG_PER_LB)} lb (${metric})`;
};

module.exports = { HEIGHT_UNITS, WEIGHT_UNITS, CM_PER_INCH, KG_PER_LB, formatHeight, formatWeight };
