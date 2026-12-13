const express = require('express');
const { query } = require('express-validator');
const protect = require('../middleware/authMiddleware');
const validateRequest = require('../middleware/validateRequest');
const { searchFoods } = require('../controllers/foodController');

const router = express.Router();

router.get(
  '/search',
  protect,
  [query('q').optional().isString().isLength({ max: 100 }).withMessage('q must be at most 100 characters')],
  validateRequest,
  searchFoods
);

module.exports = router;
