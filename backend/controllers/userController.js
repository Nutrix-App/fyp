const bcrypt = require('bcryptjs');
const User = require('../models/User');
const MealLog = require('../models/MealLog');
const ChatConversation = require('../models/ChatConversation');

const SALT_ROUNDS = 12;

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
  // NutriBot chat threads also reference the user — same cascade reasoning
  // as MealLog (added 2026-09-11 alongside the ChatConversation model;
  // without this, deleted accounts would leave orphaned chat history).
  await ChatConversation.deleteMany({ userId });
  await User.findByIdAndDelete(userId);

  res.status(200).json({ message: 'Account deleted successfully' });
};

// @route PUT /api/users/email
// Change-Email screen (Account & Security). Requires the current password
// to confirm identity, same as changePassword below — Google-only accounts
// (no password on file) get the same generic-ish rejection pattern used by
// authController.login's `!user.password` guard, so bcrypt.compare never
// sees `undefined`.
const changeEmail = async (req, res) => {
  const { currentPassword, newEmail } = req.body;

  const user = await User.findById(req.user._id);
  if (!user) {
    return res.status(404).json({ message: 'User not found' });
  }

  if (!user.password) {
    return res.status(400).json({
      message: 'This account signed up with Google and has no password to verify — email cannot be changed this way.',
    });
  }

  const isMatch = await bcrypt.compare(currentPassword, user.password);
  if (!isMatch) {
    return res.status(401).json({ message: 'Current password is incorrect' });
  }

  const existing = await User.findOne({ email: newEmail });
  if (existing && String(existing._id) !== String(user._id)) {
    return res.status(409).json({ message: 'An account with this email already exists' });
  }

  user.email = newEmail;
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

// @route PUT /api/users/password
// Account & Security's password-change screen.
const changePassword = async (req, res) => {
  const { currentPassword, newPassword } = req.body;

  const user = await User.findById(req.user._id);
  if (!user) {
    return res.status(404).json({ message: 'User not found' });
  }

  if (!user.password) {
    return res.status(400).json({
      message: 'This account signed up with Google and has no password to verify — password cannot be changed this way.',
    });
  }

  const isMatch = await bcrypt.compare(currentPassword, user.password);
  if (!isMatch) {
    return res.status(401).json({ message: 'Current password is incorrect' });
  }

  user.password = await bcrypt.hash(newPassword, SALT_ROUNDS);
  await user.save();

  res.status(200).json({ message: 'Password changed successfully' });
};

module.exports = { getMe, updateSetup, deleteMe, changeEmail, changePassword };
