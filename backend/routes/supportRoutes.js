const express = require('express');
const { body } = require('express-validator');
const protect = require('../middleware/authMiddleware');
const validateRequest = require('../middleware/validateRequest');
const { supportLimiter } = require('../middleware/rateLimiter');
const { sendSupportMessage, CATEGORIES } = require('../controllers/supportController');

const router = express.Router();

router.post(
  '/',
  protect,
  supportLimiter,
  [
    body('category').isIn(Object.keys(CATEGORIES)).withMessage('category must be problem, question, or feedback'),
    body('message')
      .isString()
      .withMessage('Please write your message')
      .bail()
      .trim()
      .isLength({ min: 10, max: 2000 })
      .withMessage('Your message should be 10 to 2000 characters'),
    body('appVersion').optional().isString().isLength({ max: 40 }),
    body('platform').optional().isString().isLength({ max: 40 }),
  ],
  validateRequest,
  sendSupportMessage
);

module.exports = router;
