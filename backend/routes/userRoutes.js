const express = require('express');
const { body } = require('express-validator');
const {
  getMe,
  updateSetup,
  updateBirthday,
  deleteMe,
  changeEmail,
  changePassword,
} = require('../controllers/userController');
const { uploadPhoto, getPhoto, deletePhoto } = require('../controllers/profilePhotoController');
const { MAX_PHOTO_BYTES } = require('../models/ProfilePhoto');
const validateRequest = require('../middleware/validateRequest');
const protect = require('../middleware/authMiddleware');
const { uploadSinglePhoto } = require('../middleware/upload');
const { dateOfBirthError, adultDateOfBirthError } = require('../utils/age');
const { HEIGHT_UNITS, WEIGHT_UNITS } = require('../utils/units');
const { MIN_CALORIE_GOAL, MAX_CALORIE_GOAL } = require('../utils/healthMetrics');

// "YYYY-MM-DD", a real date, not in the future, age 1-120.
const dateOfBirthRule = (field, check = dateOfBirthError) =>
  field.custom((value) => {
    const error = check(value);
    if (error) throw new Error(error);
    return true;
  });

const router = express.Router();

router.get('/me', protect, getMe);

// Profile photo, stored in MongoDB (ProfilePhoto collection).
router.get('/me/photo', protect, getPhoto);
router.put('/me/photo', protect, uploadSinglePhoto('photo', { maxBytes: MAX_PHOTO_BYTES }), uploadPhoto);
router.delete('/me/photo', protect, deletePhoto);

router.put(
  '/setup',
  protect,
  [
    body('gender').optional().isIn(['male', 'female', 'other']),
    body('age').optional().isInt({ min: 1, max: 120 }),
    // Setup creates the account, so it needs an adult date of birth.
    dateOfBirthRule(body('dateOfBirth').optional({ values: 'null' }), adultDateOfBirthError),
    body('height').optional().isFloat({ min: 1 }),
    body('weight').optional().isFloat({ min: 1 }),
    body('activityLevel').optional().isIn(['sedentary', 'light', 'moderate', 'active']),
    body('goal').optional().isIn(['lose_weight', 'maintain_weight', 'gain_weight']),
    body('targetWeight').optional().isFloat({ min: 1 }),
    body('heightUnit').optional().isIn(HEIGHT_UNITS).withMessage('heightUnit must be cm or ftin'),
    body('weightUnit').optional().isIn(WEIGHT_UNITS).withMessage('weightUnit must be kg or lb'),
    body('customCalorieGoal')
      .optional({ values: 'null' })
      .isFloat({ min: MIN_CALORIE_GOAL, max: MAX_CALORIE_GOAL })
      .withMessage(`customCalorieGoal must be between ${MIN_CALORIE_GOAL} and ${MAX_CALORIE_GOAL} kcal`),
  ],
  validateRequest,
  updateSetup
);

router.delete('/me', protect, deleteMe);

router.put('/birthday', protect, [dateOfBirthRule(body('dateOfBirth'))], validateRequest, updateBirthday);

router.put(
  '/email',
  protect,
  [
    body('currentPassword').notEmpty().withMessage('Current password is required'),
    body('newEmail').isEmail().withMessage('A valid email is required').normalizeEmail(),
  ],
  validateRequest,
  changeEmail
);

router.put(
  '/password',
  protect,
  [
    body('currentPassword').notEmpty().withMessage('Current password is required'),
    body('newPassword').isLength({ min: 8 }).withMessage('New password must be at least 8 characters'),
  ],
  validateRequest,
  changePassword
);

module.exports = router;
