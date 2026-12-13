const express = require('express');
const { body, param } = require('express-validator');
const protect = require('../middleware/authMiddleware');
const validateRequest = require('../middleware/validateRequest');
const {
  getProgress,
  startChallenge,
  completeChallengeDay,
  saveCustomPlan,
  deleteCustomPlan,
  saveMonthlyPlan,
} = require('../controllers/exerciseController');

const router = express.Router();

// Ids made by the app: letters, digits, "_" and "-" only.
const ID_PATTERN = /^[A-Za-z0-9_-]{1,64}$/;
const MAX_DAY = 60;

const challengeId = param('challengeId').matches(ID_PATTERN).withMessage('invalid challenge id');

router.get('/progress', protect, getProgress);

router.post('/challenges/:challengeId/start', protect, [challengeId], validateRequest, startChallenge);

router.post(
  '/challenges/:challengeId/days/:day',
  protect,
  [challengeId, param('day').isInt({ min: 1, max: MAX_DAY }).withMessage(`day must be 1-${MAX_DAY}`)],
  validateRequest,
  completeChallengeDay
);

router.post(
  '/custom-plans',
  protect,
  [
    body('planId').isString().matches(ID_PATTERN).withMessage('invalid planId'),
    body('title').isString().trim().isLength({ min: 1, max: 120 }).withMessage('title is required (max 120)'),
    body('bodyParts').isArray({ max: 10 }).withMessage('bodyParts must be a list'),
    body('bodyParts.*').isString().isLength({ max: 40 }),
    body('level')
      .isIn(['beginner', 'intermediate', 'advanced'])
      .withMessage('level must be beginner, intermediate, or advanced'),
    body('durationMinutes').isInt({ min: 1, max: 240 }).withMessage('durationMinutes must be 1-240'),
    body('exerciseIds').isArray({ min: 1, max: 50 }).withMessage('exerciseIds must have 1-50 items'),
    body('exerciseIds.*').isString().matches(ID_PATTERN),
    body('createdAt').optional().isISO8601().withMessage('createdAt must be a date'),
  ],
  validateRequest,
  saveCustomPlan
);

router.delete(
  '/custom-plans/:planId',
  protect,
  [param('planId').matches(ID_PATTERN).withMessage('invalid plan id')],
  validateRequest,
  deleteCustomPlan
);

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
  ],
  validateRequest,
  saveMonthlyPlan
);

module.exports = router;
