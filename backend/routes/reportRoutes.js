const express = require('express');
const { body, query } = require('express-validator');
const protect = require('../middleware/authMiddleware');
const validateRequest = require('../middleware/validateRequest');
const { reportEmailLimiter } = require('../middleware/rateLimiter');
const { exportReport, emailReport } = require('../controllers/reportController');

const router = express.Router();

const PERIOD_VALUES = ['week', 'month', 'year'];
const periodMessage = 'period must be week, month or year';

router.get('/export', protect, [query('period').isIn(PERIOD_VALUES).withMessage(periodMessage)], validateRequest, exportReport);

router.post(
  '/email',
  protect,
  reportEmailLimiter,
  [body('period').isIn(PERIOD_VALUES).withMessage(periodMessage)],
  validateRequest,
  emailReport
);

module.exports = router;
