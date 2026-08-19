const User = require('../models/User');

// @route GET /api/users/me
const getMe = async (req, res) => {
  res.status(200).json({ user: req.user });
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

module.exports = { getMe, updateSetup };
