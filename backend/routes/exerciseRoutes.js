const express = require('express');
const { body } = require('express-validator');
const protect = require('../middleware/authMiddleware');
const validateRequest = require('../middleware/validateRequest');
const { getProgress, saveMonthlyPlan, addWorkout } = require('../controllers/exerciseController');

const router = express.Router();

// Ids made by the app: letters, digits, "_" and "-" only.
const ID_PATTERN = /^[A-Za-z0-9_-]{1,64}$/;

router.get('/progress', protect, getProgress);

router.put(
  '/monthly-plan',
  protect,
  [
    body('level')
      .optional({ values: 'null' })
      .isIn(['light', 'moderate', 'heavy'])
      .withMessage('level must be light, moderate, heavy, or null'),
    body('startedAt').optional({ values: 'null' }).isISO8601().withMessage('startedAt must be a date'),
    body('completedDays').optional().isArray({ max: 31 }).withMessage('completedDays must be a list'),
    body('completedDays.*').isInt({ min: 1, max: 31 }).withMessage('completedDays must be 1-31'),
    body('effort').optional().isInt({ min: -2, max: 2 }).withMessage('effort must be -2 to 2'),
    body('swaps').optional().isArray({ max: 200 }).withMessage('swaps must be a list'),
    body('swaps.*.day').isInt({ min: 1, max: 31 }).withMessage('swap day must be 1-31'),
    body('swaps.*.from').isString().matches(ID_PATTERN).withMessage('invalid swap'),
    body('swaps.*.to').isString().matches(ID_PATTERN).withMessage('invalid swap'),
    body('partial').optional({ values: 'null' }).isObject().withMessage('partial must be an object'),
    body('partial.day').if(body('partial').isObject()).isInt({ min: 1, max: 31 }).withMessage('partial day must be 1-31'),
    body('partial.sets').if(body('partial').isObject()).isArray({ max: 20 }).withMessage('partial sets must be a list'),
    body('partial.sets.*.id').isString().matches(ID_PATTERN).withMessage('invalid exercise id'),
    body('partial.sets.*.done').isInt({ min: 0, max: 10 }).withMessage('done must be 0-10'),
  ],
  validateRequest,
  saveMonthlyPlan
);

router.post(
  '/workouts',
  protect,
  [
    body('workoutId').isString().matches(ID_PATTERN).withMessage('invalid workoutId'),
    body('planDay').optional({ values: 'null' }).isInt({ min: 1, max: 31 }).withMessage('planDay must be 1-31'),
    body('title').isString().trim().isLength({ min: 1, max: 120 }).withMessage('title is required (max 120)'),
    body('minutes').isInt({ min: 1, max: 240 }).withMessage('minutes must be 1-240'),
    body('kcal').isInt({ min: 0, max: 5000 }).withMessage('kcal must be 0-5000'),
    body('exerciseCount').isInt({ min: 0, max: 50 }).withMessage('exerciseCount must be 0-50'),
    body('setsDone').optional().isInt({ min: 0, max: 200 }).withMessage('setsDone must be 0-200'),
    body('seconds').optional().isInt({ min: 0, max: 20000 }).withMessage('seconds must be 0-20000'),
    body('complete').optional().isBoolean({ strict: true }).withMessage('complete must be true or false'),
    body('completedAt').optional().isISO8601().withMessage('completedAt must be a date'),
  ],
  validateRequest,
  addWorkout
);

module.exports = router;
