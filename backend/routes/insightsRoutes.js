const express = require('express');
const { getInsights } = require('../controllers/insightsController');
const protect = require('../middleware/authMiddleware');

const router = express.Router();

// Read-only, no params — the whole response is derived from the
// authenticated user's own profile + meal logs.
router.get('/', protect, getInsights);

module.exports = router;
