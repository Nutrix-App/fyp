const express = require('express');
const { query } = require('express-validator');
const protect = require('../middleware/authMiddleware');
const validateRequest = require('../middleware/validateRequest');
const { searchFoods, listCategories } = require('../controllers/foodController');
const { CATEGORY_KEYS } = require('../utils/foodCategories');

const router = express.Router();

router.get(
  '/search',
  protect,
  [
    query('q').optional().isString().isLength({ max: 100 }).withMessage('q must be at most 100 characters'),
    query('category').optional().isIn(CATEGORY_KEYS).withMessage('Unknown category'),
  ],
  validateRequest,
  searchFoods
);

router.get('/categories', protect, listCategories);

module.exports = router;
