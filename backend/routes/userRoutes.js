const express = require('express');
const { body } = require('express-validator');
const {
  getMe,
  updateSetup,
  deleteMe,
  changeEmail,
  changePassword,
} = require('../controllers/userController');
const { uploadPhoto, getPhoto, deletePhoto } = require('../controllers/profilePhotoController');
const { MAX_PHOTO_BYTES } = require('../models/ProfilePhoto');
const validateRequest = require('../middleware/validateRequest');
const protect = require('../middleware/authMiddleware');
const { uploadSinglePhoto } = require('../middleware/upload');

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
