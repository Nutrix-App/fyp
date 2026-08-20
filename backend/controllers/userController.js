const User = require('../models/User');
const MealLog = require('../models/MealLog');

// @route GET /api/users/me
const getMe = async (req, res) => {
  const user = req.user;
  // Explicit field list (matches updateSetup's response shape) — req.user
  // is the full Mongoose doc (minus password), and returning it directly
  // would leak internals (resetPasswordOTP hash, googleId, __v) and use
  // `_id` instead of `id`, which the Flutter client expects.
  res.status(200).json({
    user: {
      id: user._id,
      name: user.name,
      email: user.email,
      gender: user.gender,
      age: user.age,
      height: user.height,
      weight: user.weight,
      activityLevel: user.activityLevel,
      goal: user.goal,
      targetWeight: user.targetWeight,
      isSetupComplete: user.isSetupComplete,
    },
  });
};

// @route PUT /api/users/setup
// Saves the onboarding data collected across Identity -> Stats -> Goal.
const updateSetup = async (req, res) => {
  const { gender, age, height, weight, activityLevel, goal, targetWeight } = req.body;

  const user = await User.findById(req.user._id);
  if (!user) {
    return res.status(404).json({ message: 'User not found' });
  }

  if (gender !== undefined) user.gender = gender;
  if (age !== undefined) user.age = age;
  if (height !== undefined) user.height = height;
  if (weight !== undefined) user.weight = weight;
  if (activityLevel !== undefined) user.activityLevel = activityLevel;
  if (goal !== undefined) user.goal = goal;
  if (targetWeight !== undefined) user.targetWeight = targetWeight;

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

  res.status(200).json({
    user: {
      id: user._id,
      name: user.name,
      email: user.email,
      gender: user.gender,
      age: user.age,
      height: user.height,
      weight: user.weight,
      activityLevel: user.activityLevel,
      goal: user.goal,
      targetWeight: user.targetWeight,
      isSetupComplete: user.isSetupComplete,
    },
  });
};

// @route DELETE /api/users/me
// Deletes the authenticated user's account and all data tied to it.
// MealLog is the only collection referencing users (see MealLog.js's
// `userId` field) — FoodNutrition is a global reference table, not
// per-user, so nothing to cascade there (it's also currently unused/empty
// — see CLAUDE.md). Meal-log photos are referenced by URL only
// (MealLog.imageUrl); there's no image-storage integration wired up yet
// (Cloudinary is still unconfirmed), so there's nothing else to clean up
// on that front.
const deleteMe = async (req, res) => {
  const userId = req.user._id;

  await MealLog.deleteMany({ userId });
  await User.findByIdAndDelete(userId);

  res.status(200).json({ message: 'Account deleted successfully' });
};

module.exports = { getMe, updateSetup, deleteMe };
