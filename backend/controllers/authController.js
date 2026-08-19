const bcrypt = require('bcryptjs');
const { OAuth2Client } = require('google-auth-library');
const User = require('../models/User');
const generateToken = require('../utils/generateToken');
const { generateOTP, hashOTP } = require('../utils/otp');
const sendEmail = require('../utils/sendEmail');

const SALT_ROUNDS = 12;

// Same Web Client ID the Flutter app passes as `serverClientId` to
// google_sign_in — that's what ends up as the ID token's `aud` claim on
// every platform (Android/iOS/web alike), so it's what we verify against.
const googleClient = new OAuth2Client(process.env.GOOGLE_WEB_CLIENT_ID);

// @route POST /api/auth/signup
const signup = async (req, res) => {
  const { name, email, password } = req.body;

  const existingUser = await User.findOne({ email });
  if (existingUser) {
    return res.status(409).json({ message: 'An account with this email already exists' });
  }

  const hashedPassword = await bcrypt.hash(password, SALT_ROUNDS);
  const user = await User.create({ name, email, password: hashedPassword });

  const token = generateToken(user._id);
  res.status(201).json({
    token,
    user: {
      id: user._id,
      name: user.name,
      email: user.email,
      isSetupComplete: user.isSetupComplete,
    },
  });
};

// @route POST /api/auth/login
const login = async (req, res) => {
  const { email, password } = req.body;
  const genericError = { message: 'Invalid email or password' };

  const user = await User.findOne({ email });
  // No password on file means a Google-signin-only account — same generic
  // error as a wrong password, so this never reveals a Google account
  // exists for that email.
  if (!user || !user.password) {
    return res.status(401).json(genericError);
  }

  const isMatch = await bcrypt.compare(password, user.password);
  if (!isMatch) {
    return res.status(401).json(genericError);
  }

  const token = generateToken(user._id);
  res.status(200).json({
    token,
    user: {
      id: user._id,
      name: user.name,
      email: user.email,
      isSetupComplete: user.isSetupComplete,
    },
  });
};

// @route POST /api/auth/forgot-password
const forgotPassword = async (req, res) => {
  const { email } = req.body;
  const genericResponse = { message: 'If that email is registered, an OTP has been sent' };

  const user = await User.findOne({ email });
  if (!user) {
    // Don't reveal whether the email exists.
    return res.status(200).json(genericResponse);
  }

  const { otp, hashedOTP, expiresAt } = generateOTP();
  user.resetPasswordOTP = hashedOTP;
  user.resetPasswordOTPExpires = expiresAt;
  await user.save();

  await sendEmail({
    to: user.email,
    subject: 'NutriX — Password Reset OTP',
    html: `<p>Your NutriX password reset OTP is:</p><h2>${otp}</h2><p>This code expires in 10 minutes.</p>`,
  });

  res.status(200).json(genericResponse);
};

// @route POST /api/auth/reset-password
const resetPassword = async (req, res) => {
  const { email, otp, newPassword } = req.body;

  const user = await User.findOne({ email });
  if (!user || !user.resetPasswordOTP || !user.resetPasswordOTPExpires) {
    return res.status(400).json({ message: 'Invalid or expired OTP' });
  }

  if (user.resetPasswordOTPExpires < new Date()) {
    return res.status(400).json({ message: 'Invalid or expired OTP' });
  }

  if (hashOTP(otp) !== user.resetPasswordOTP) {
    return res.status(400).json({ message: 'Invalid or expired OTP' });
  }

  user.password = await bcrypt.hash(newPassword, SALT_ROUNDS);
  user.resetPasswordOTP = null;
  user.resetPasswordOTPExpires = null;
  await user.save();

  res.status(200).json({ message: 'Password reset successful' });
};

// @route POST /api/auth/google-signin
const googleSignin = async (req, res) => {
  const { idToken } = req.body;

  let payload;
  try {
    const ticket = await googleClient.verifyIdToken({
      idToken,
      audience: process.env.GOOGLE_WEB_CLIENT_ID,
    });
    payload = ticket.getPayload();
  } catch (err) {
    return res.status(401).json({ message: 'Invalid Google sign-in token' });
  }

  const { sub: googleId, email, name } = payload;

  let user = await User.findOne({ googleId });
  if (!user) {
    // Kept simple for now: if this email already has a password-based
    // account, we don't link them — the unique-email index rejects the
    // insert and we surface that as a clear message instead of a raw
    // duplicate-key error.
    try {
      user = await User.create({ name: name || email, email, googleId });
    } catch (err) {
      if (err.code === 11000) {
        return res.status(409).json({
          message: 'An account with this email already exists. Please log in with your password instead.',
        });
      }
      throw err;
    }
  }

  const token = generateToken(user._id);
  res.status(200).json({
    token,
    user: {
      id: user._id,
      name: user.name,
      email: user.email,
      isSetupComplete: user.isSetupComplete,
    },
  });
};

module.exports = { signup, login, forgotPassword, resetPassword, googleSignin };
