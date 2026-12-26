const express = require('express');
const { body } = require('express-validator');
const {
  signup,
  login,
  forgotPassword,
  resetPassword,
  googleSignin,
} = require('../controllers/authController');
const validateRequest = require('../middleware/validateRequest');
const {
  loginLimiter,
  forgotPasswordLimiter,
  signupLimiter,
  googleSigninLimiter,
} = require('../middleware/rateLimiter');

const router = express.Router();

router.post(
  '/signup',
  signupLimiter,
  [
    body('name').trim().notEmpty().withMessage('Name is required')
      .isLength({ max: 60 }).withMessage('Name must be 60 characters or fewer'),
    body('email').isEmail().withMessage('Valid email is required').normalizeEmail(),
    // bcrypt only uses the first 72 bytes, so a longer password adds nothing.
    body('password').isLength({ min: 8, max: 72 }).withMessage('Password must be 8 to 72 characters'),
  ],
  validateRequest,
  signup
);

router.post(
  '/login',
  loginLimiter,
  [
    body('email').isEmail().withMessage('Valid email is required').normalizeEmail(),
    body('password').notEmpty().withMessage('Password is required'),
  ],
  validateRequest,
  login
);

router.post(
  '/forgot-password',
  forgotPasswordLimiter,
  [body('email').isEmail().withMessage('Valid email is required').normalizeEmail()],
  validateRequest,
  forgotPassword
);

router.post(
  '/reset-password',
  forgotPasswordLimiter,
  [
    body('email').isEmail().withMessage('Valid email is required').normalizeEmail(),
    body('otp').isLength({ min: 6, max: 6 }).withMessage('OTP must be 6 digits'),
    body('newPassword').isLength({ min: 8 }).withMessage('Password must be at least 8 characters'),
  ],
  validateRequest,
  resetPassword
);

router.post(
  '/google-signin',
  googleSigninLimiter,
  [
    body().custom((_, { req }) => {
      const { idToken, accessToken } = req.body;
      const isText = (v) => typeof v === 'string' && v.length > 0;
      if (!isText(idToken) && !isText(accessToken)) throw new Error('idToken or accessToken is required');
      return true;
    }),
  ],
  validateRequest,
  googleSignin
);

module.exports = router;
