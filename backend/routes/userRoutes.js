const express = require('express');
const { body } = require('express-validator');
const { getMe, updateSetup, deleteMe } = require('../controllers/userController');
const validateRequest = require('../middleware/validateRequest');
const protect = require('../middleware/authMiddleware');

const router = express.Router();

router.get('/me', protect, getMe);

router.put(
  '/setup',
  protect,
  [
    body('gender').optional().isIn(['male', 'female', 'other']),
    body('age').optional().isInt({ min: 1, max: 120 }),
    body('height').optional().isFloat({ min: 1 }),
    body('weight').optional().isFloat({ min: 1 }),
    body('activityLevel').optional().isIn(['sedentary', 'light', 'moderate', 'active']),
    body('goal').optional().isIn(['lose_weight', 'maintain_weight', 'gain_weight']),
    body('targetWeight').optional().isFloat({ min: 1 }),
  ],
  validateRequest,
  updateSetup
);

router.delete('/me', protect, deleteMe);

module.exports = router;
