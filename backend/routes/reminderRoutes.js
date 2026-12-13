const express = require('express');
const { body, param } = require('express-validator');
const protect = require('../middleware/authMiddleware');
const validateRequest = require('../middleware/validateRequest');
const { MEAL_TYPES } = require('../models/ReminderList');
const {
  getReminders,
  addReminder,
  updateReminder,
  deleteReminder,
} = require('../controllers/reminderController');

const router = express.Router();

const hour = (optional) =>
  (optional ? body('hour').optional() : body('hour')).isInt({ min: 0, max: 23 }).withMessage('hour must be 0-23');
const minute = (optional) =>
  (optional ? body('minute').optional() : body('minute'))
    .isInt({ min: 0, max: 59 })
    .withMessage('minute must be 0-59');
const reminderId = param('id').isMongoId().withMessage('invalid reminder id');

router.get('/', protect, getReminders);

router.post(
  '/',
  protect,
  [
    body('mealType').isIn(MEAL_TYPES).withMessage('mealType must be breakfast, lunch, dinner, or snack'),
    hour(false),
    minute(false),
    body('enabled').optional().isBoolean({ strict: true }).withMessage('enabled must be true or false'),
  ],
  validateRequest,
  addReminder
);

router.patch(
  '/:id',
  protect,
  [
    reminderId,
    hour(true),
    minute(true),
    body('enabled').optional().isBoolean({ strict: true }).withMessage('enabled must be true or false'),
  ],
  validateRequest,
  updateReminder
);

router.delete('/:id', protect, [reminderId], validateRequest, deleteReminder);

module.exports = router;
