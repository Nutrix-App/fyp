const bcrypt = require('bcryptjs');
const User = require('../models/User');
const MealLog = require('../models/MealLog');
const ChatConversation = require('../models/ChatConversation');
const ExerciseProgress = require('../models/ExerciseProgress');
const ReminderList = require('../models/ReminderList');
const ProfilePhoto = require('../models/ProfilePhoto');
const { applyProfileFields } = require('../utils/applyProfileFields');
const { effectiveAge, parseDateOnly, toDateOnlyString } = require('../utils/age');

const SALT_ROUNDS = 12;

// The user fields the app gets back (never the password hash, OTP, googleId
// or `_id`). `age` comes from the date of birth when there is one.
const toUserResponse = (user) => ({
  id: user._id,
  name: user.name,
  email: user.email,
  gender: user.gender,
  age: effectiveAge(user),
  dateOfBirth: toDateOnlyString(user.dateOfBirth),
  height: user.height,
  weight: user.weight,
  activityLevel: user.activityLevel,
  goal: user.goal,
  targetWeight: user.targetWeight,
  heightUnit: user.heightUnit || 'cm',
  weightUnit: user.weightUnit || 'kg',
  customCalorieGoal: user.customCalorieGoal ?? null,
  isSetupComplete: user.isSetupComplete,
});

// @route GET /api/users/me
const getMe = async (req, res) => {
  const user = req.user;
  // Explicit field list (matches updateSetup's response shape) — req.user
  // is the full Mongoose doc (minus password), and returning it directly
  // would leak internals (resetPasswordOTP hash, googleId, __v) and use
  // `_id` instead of `id`, which the Flutter client expects.
  res.status(200).json({
    user: toUserResponse(user),
  });
};

// @route PUT /api/users/setup
// Saves the onboarding data collected across Identity -> Stats -> Goal.
// Every field is optional, so Edit Stats and Profile -> Units use it too.
const updateSetup = async (req, res) => {
  const { gender, height, weight, activityLevel, goal, targetWeight, heightUnit, weightUnit } = req.body;
  // Only touched when sent; an explicit null switches back to AUTO.
  const customCalorieGoal = Object.prototype.hasOwnProperty.call(req.body, 'customCalorieGoal')
    ? req.body.customCalorieGoal
    : undefined;
  // A date of birth (validated in userRoutes.js) wins over a typed age.
  const dateOfBirth = req.body.dateOfBirth ? parseDateOnly(req.body.dateOfBirth) : undefined;
  const age = dateOfBirth ? undefined : req.body.age;

  const user = await User.findById(req.user._id);
  if (!user) {
    return res.status(404).json({ message: 'User not found' });
  }

  await applyProfileFields(user, {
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
  });

  res.status(200).json({
    user: toUserResponse(user),
  });
};

// @route PUT /api/users/birthday
// Profile -> Birthday: add or change the date of birth (older accounts only
// typed an age). The age is then worked out from it.
const updateBirthday = async (req, res) => {
  const user = await User.findById(req.user._id);
  if (!user) {
    return res.status(404).json({ message: 'User not found' });
  }
  await applyProfileFields(user, { dateOfBirth: parseDateOnly(req.body.dateOfBirth) });
  res.status(200).json({ user: toUserResponse(user) });
};

// @route DELETE /api/users/me
// Deletes the authenticated user's account and all data tied to it.
// MealLog, ChatConversation, ExerciseProgress and ReminderList are the collections that reference users
// (their `userId` field); all are deleted below. Meal-log photos are
// referenced by URL only (MealLog.imageUrl); there's no image-storage integration wired up yet
// (Cloudinary is still unconfirmed), so there's nothing else to clean up
// on that front.
const deleteMe = async (req, res) => {
  const userId = req.user._id;

  await MealLog.deleteMany({ userId });
  // NutriBot chat threads also reference the user — same cascade reasoning
  // as MealLog (added 2026-09-11 alongside the ChatConversation model;
  // without this, deleted accounts would leave orphaned chat history).
  await ChatConversation.deleteMany({ userId });
  // Exercise-tab progress (challenges, custom plans, monthly plan).
  await ExerciseProgress.deleteMany({ userId });
  // Meal reminders.
  await ReminderList.deleteMany({ userId });
  // Profile photo.
  await ProfilePhoto.deleteMany({ userId });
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
    user: toUserResponse(user),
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

module.exports = { getMe, updateSetup, updateBirthday, deleteMe, changeEmail, changePassword };
