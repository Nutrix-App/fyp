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
  const user = await User.findOne({ email });
  if (!user) {
    // The team's choice (2026-12-26): tell the user on this screen that the
    // email isn't registered, instead of moving on to an OTP that never
    // comes. This does show whether an email has an account; the route's
    // rate limit (forgotPasswordLimiter) keeps checking many emails slow.
    return res.status(404).json({
      message: "This email isn't registered with NutriX. Enter the email you signed up with.",
    });
  }

  const { otp, hashedOTP, expiresAt } = generateOTP();
  user.resetPasswordOTP = hashedOTP;
  user.resetPasswordOTPExpires = expiresAt;
  user.resetPasswordAttempts = 0;
  await user.save();

  await sendEmail({
    to: user.email,
    subject: 'NutriX — Password Reset OTP',
    html: `<p>Your NutriX password reset OTP is:</p><h2>${otp}</h2><p>This code expires in 10 minutes.</p>`,
  });

  res.status(200).json({ message: 'We sent a code to your email.' });
};

const MAX_OTP_ATTEMPTS = 5;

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
    // A 6-digit code can't be guessed in 5 tries: after that it is dropped
    // and a new one has to be requested (whatever IP the tries come from).
    user.resetPasswordAttempts = (user.resetPasswordAttempts || 0) + 1;
    if (user.resetPasswordAttempts >= MAX_OTP_ATTEMPTS) {
      user.resetPasswordOTP = null;
      user.resetPasswordOTPExpires = null;
      user.resetPasswordAttempts = 0;
      await user.save();
      return res.status(400).json({ message: 'Too many wrong codes. Please request a new code.' });
    }
    await user.save();
    return res.status(400).json({ message: 'Invalid or expired OTP' });
  }

  user.password = await bcrypt.hash(newPassword, SALT_ROUNDS);
  user.resetPasswordOTP = null;
  user.resetPasswordOTPExpires = null;
  user.resetPasswordAttempts = 0;
  await user.save();

  res.status(200).json({ message: 'Password reset successful' });
};

// Who an ID token says the user is. Throws if the token is not valid.
const profileFromIdToken = async (idToken) => {
  const ticket = await googleClient.verifyIdToken({
    idToken,
    audience: process.env.GOOGLE_WEB_CLIENT_ID,
  });
  const { sub, email, name } = ticket.getPayload();
  return { sub, email, name };
};

// Who an OAuth access token says the user is (the web app signs in with its own
// button, and a browser only gets an access token that way). Google confirms the
// token, and it must have been issued to OUR client id, so a token another app
// got for the same person cannot be used to sign in here. The email must be
// verified, because it decides which account the user lands in.
const profileFromAccessToken = async (accessToken) => {
  const info = await googleClient.getTokenInfo(accessToken);
  if (info.aud !== process.env.GOOGLE_WEB_CLIENT_ID) throw new Error('token is for another app');
  // Google's tokeninfo answers with the string "true"; the typings say boolean.
  const verified = info.email_verified === true || info.email_verified === 'true';
  if (!info.sub || !info.email || !verified) throw new Error('email not verified');

  let name;
  try {
    const res = await fetch('https://www.googleapis.com/oauth2/v3/userinfo', {
      headers: { Authorization: `Bearer ${accessToken}` },
    });
    if (res.ok) name = (await res.json()).name;
  } catch (err) {
    // The name is only a nicety; the sign-in does not depend on it.
  }
  return { sub: info.sub, email: info.email, name };
};

// @route POST /api/auth/google-signin
// Body: { idToken } (Android/iOS) or { accessToken } (web).
const googleSignin = async (req, res) => {
  const { idToken, accessToken } = req.body;

  let payload;
  try {
    payload = idToken ? await profileFromIdToken(idToken) : await profileFromAccessToken(accessToken);
  } catch (err) {
    return res.status(401).json({ message: 'Invalid Google sign-in token' });
  }

  const { sub: googleId, email, name } = payload;

  let user = await User.findOne({ googleId });
  if (!user) {
    // If this email already has a password-based account (no googleId yet),
    // link this Google identity to it instead of creating a duplicate user —
    // same email should always resolve to the same account.
    const existingByEmail = await User.findOne({ email });
    if (existingByEmail) {
      existingByEmail.googleId = googleId;
      await existingByEmail.save();
      user = existingByEmail;
    } else {
      user = await User.create({ name: name || email, email, googleId });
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
