const { ageFromDob } = require('./age');

// Shared by PUT /api/users/setup (userController.js's updateSetup) and
// NutriBot's confirmed profile_update flow (services/chatService.js) —
// one source of truth for "how a Setup field gets written" and "what
// counts as a complete setup", so the two paths can never drift apart.
const applyProfileFields = async (user, fields) => {
  const {
    gender,
    age,
    dateOfBirth,
    height,
    weight,
    activityLevel,
    goal,
    targetWeight,
    heightUnit,
    weightUnit,
    customCalorieGoal,
  } = fields;

  if (gender !== undefined) user.gender = gender;
  if (age !== undefined) user.age = age;
  if (dateOfBirth !== undefined) user.dateOfBirth = dateOfBirth; // a Date (UTC midnight)
  // With a date of birth, the stored age is always the one worked out from it.
  if (user.dateOfBirth) user.age = ageFromDob(user.dateOfBirth);
  if (height !== undefined) user.height = height;
  if (weight !== undefined) user.weight = weight;
  if (activityLevel !== undefined) user.activityLevel = activityLevel;
  if (goal !== undefined) user.goal = goal;
  if (targetWeight !== undefined) user.targetWeight = targetWeight;
  if (heightUnit !== undefined) user.heightUnit = heightUnit;
  if (weightUnit !== undefined) user.weightUnit = weightUnit;
  // null switches back to AUTO.
  if (customCalorieGoal !== undefined) {
    user.customCalorieGoal = customCalorieGoal == null ? null : Math.round(customCalorieGoal);
  }

  if (
    user.gender &&
    user.age &&
    user.height &&
    user.weight &&
    user.activityLevel &&
    user.goal &&
    user.targetWeight
  ) {
    user.isSetupComplete = true;
  }

  await user.save();
  return user;
};

module.exports = { applyProfileFields };
