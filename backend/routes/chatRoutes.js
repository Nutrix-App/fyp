const express = require('express');
const { body } = require('express-validator');
const {
  postChat,
  getConversations,
  getConversation,
} = require('../controllers/chatController');
const validateRequest = require('../middleware/validateRequest');
const protect = require('../middleware/authMiddleware');
const { chatLimiter } = require('../middleware/rateLimiter');

const router = express.Router();

// More specific routes first (Express matches in order).
router.get('/conversations', protect, getConversations);
router.get('/conversations/:id', protect, getConversation);

router.post(
  '/',
  protect,
  chatLimiter,
  [
    body('message').trim().notEmpty().withMessage('message is required').isLength({ max: 2000 }),
    body('conversationId').optional().isString(),
    // Today's workout as the app's plan has it (for "which exercise today?").
    body('workout').optional().isObject(),
  ],
  validateRequest,
  postChat
);

module.exports = router;
