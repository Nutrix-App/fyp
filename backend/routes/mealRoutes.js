const express = require('express');
const { body, query } = require('express-validator');
const {
  logMeal,
  getMeals,
  getMealsHistory,
  deleteMeal,
  updateMeal,
  analyzePhoto,
} = require('../controllers/mealController');
const validateRequest = require('../middleware/validateRequest');
const protect = require('../middleware/authMiddleware');
const { uploadSinglePhoto } = require('../middleware/upload');
const { analyzeLimiter } = require('../middleware/rateLimiter');

const router = express.Router();

// Registered before '/' — a distinct static path, but kept alongside
// '/history' at the top for the same "specific route first" clarity.
router.post('/analyze', protect, analyzeLimiter, uploadSinglePhoto('photo'), analyzePhoto);

router.post(
  '/',
  protect,
  [
    body('dishName').trim().notEmpty().withMessage('dishName is required'),
    body('portionSize')
      .isIn(['small', 'medium', 'large'])
      .withMessage('portionSize must be small, medium, or large'),
    body('estimatedGrams').isFloat({ gt: 0 }).withMessage('estimatedGrams must be a positive number'),
    body('calories').isFloat({ gt: 0 }).withMessage('calories must be a positive number'),
    body('protein').optional().isFloat({ min: 0 }),
    body('carbs').optional().isFloat({ min: 0 }),
    body('fats').optional().isFloat({ min: 0 }),
    body('confidence').optional().isFloat({ min: 0, max: 100 }),
    body('foodRatio').optional().isFloat({ min: 0 }),
    body('plateDetected').optional().isBoolean(),
    body('mealType')
      .isIn(['breakfast', 'lunch', 'dinner', 'snack'])
      .withMessage('mealType must be breakfast, lunch, dinner, or snack'),
    body('imageUrl').optional().isString(),
    body('isManuallyAdjusted').optional().isBoolean(),
  ],
  validateRequest,
  logMeal
);

// Registered before '/' — Express matches routes in order, and while '/'
// only matches the exact empty path (no collision risk here), keeping the
// more specific route first is the safer default.
router.get(
  '/history',
  protect,
  [query('days').optional().isInt({ min: 1, max: 31 }).withMessage('days must be an integer 1-31')],
  validateRequest,
  getMealsHistory
);

router.get(
  '/',
  protect,
  [query('date').optional().matches(/^\d{4}-\d{2}-\d{2}$/).withMessage('date must be YYYY-MM-DD')],
  validateRequest,
  getMeals
);

router.delete('/:id', protect, deleteMeal);

router.patch(
  '/:id',
  protect,
  [
    body('dishName').optional().trim().notEmpty(),
    body('portionSize').optional().isIn(['small', 'medium', 'large']),
    body('estimatedGrams').optional().isFloat({ gt: 0 }),
    body('calories').optional().isFloat({ gt: 0 }),
    body('protein').optional().isFloat({ min: 0 }),
    body('carbs').optional().isFloat({ min: 0 }),
    body('fats').optional().isFloat({ min: 0 }),
    body('mealType').optional().isIn(['breakfast', 'lunch', 'dinner', 'snack']),
    body('imageUrl').optional().isString(),
  ],
  validateRequest,
  updateMeal
);

module.exports = router;
