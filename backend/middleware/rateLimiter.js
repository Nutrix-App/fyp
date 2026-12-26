const rateLimit = require('express-rate-limit');

// 10 attempts per 15 minutes per IP — brute-force protection on login.
const loginLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 10,
  message: { message: 'Too many login attempts. Please try again later.' },
  standardHeaders: true,
  legacyHeaders: false,
});

// 5 requests per 15 minutes per IP — prevents OTP-email spamming.
const forgotPasswordLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 5,
  message: { message: 'Too many password reset requests. Please try again later.' },
  standardHeaders: true,
  legacyHeaders: false,
});

// 20 requests per 15 minutes per IP — POST /api/meals/analyze proxies to
// ml_service (a real ML-inference call, CPU/GPU-bound), worth throttling
// more tightly than ordinary CRUD endpoints.
const analyzeLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 20,
  message: { message: 'Too many analyze requests. Please try again later.' },
  standardHeaders: true,
  legacyHeaders: false,
});

// 5 per hour per IP — each one sends a real email with a PDF attached.
const reportEmailLimiter = rateLimit({
  windowMs: 60 * 60 * 1000,
  max: 5,
  message: { message: 'Too many report emails. Please try again in an hour, or use Download.' },
  standardHeaders: true,
  legacyHeaders: false,
});

// 5 per hour per account — each one is an email to the NutriX team.
// Keyed by account (it runs after `protect`), so people on one network
// don't use up each other's messages.
const supportLimiter = rateLimit({
  windowMs: 60 * 60 * 1000,
  max: 5,
  keyGenerator: (req) => req.user._id.toString(),
  message: { message: 'You have sent several messages in the last hour. Please try again later.' },
  standardHeaders: true,
  legacyHeaders: false,
});

// 10 new accounts per hour per IP — stops scripted mass sign-ups.
const signupLimiter = rateLimit({
  windowMs: 60 * 60 * 1000,
  max: 10,
  message: { message: 'Too many accounts created from this network. Please try again later.' },
  standardHeaders: true,
  legacyHeaders: false,
});

// 20 per 15 minutes per IP — Google sign-in checks each token with Google.
const googleSigninLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 20,
  message: { message: 'Too many sign-in attempts. Please try again later.' },
  standardHeaders: true,
  legacyHeaders: false,
});

// 30 messages per 15 minutes per account — NutriBot answers use the Gemini
// API, whose free tier is small; one account can't use it all up at once.
const chatLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 30,
  keyGenerator: (req) => req.user._id.toString(),
  message: { message: "You've sent a lot of messages to NutriBot. Please wait a few minutes and try again." },
  standardHeaders: true,
  legacyHeaders: false,
});

module.exports = {
  loginLimiter,
  forgotPasswordLimiter,
  analyzeLimiter,
  reportEmailLimiter,
  supportLimiter,
  signupLimiter,
  googleSigninLimiter,
  chatLimiter,
};
