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

module.exports = { loginLimiter, forgotPasswordLimiter, analyzeLimiter };
