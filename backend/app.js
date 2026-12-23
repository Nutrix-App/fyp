const express = require('express');
const cors = require('cors');
const authRoutes = require('./routes/authRoutes');
const userRoutes = require('./routes/userRoutes');
const mealRoutes = require('./routes/mealRoutes');
const insightsRoutes = require('./routes/insightsRoutes');
const chatRoutes = require('./routes/chatRoutes');
const foodRoutes = require('./routes/foodRoutes');
const exerciseRoutes = require('./routes/exerciseRoutes');
const reminderRoutes = require('./routes/reminderRoutes');
const reportRoutes = require('./routes/reportRoutes');
const supportRoutes = require('./routes/supportRoutes');

// Express app construction only — no server start, no DB connect. Lets
// tests `require('./app')` and drive it with supertest against an
// in-memory MongoDB, without touching the real Atlas cluster or opening
// a real port. index.js is the actual entrypoint that adds both of those
// for a real run.
const app = express();

// Dev: allow all origins so the Flutter app can hit this from any device/emulator.
// Production TODO: restrict to the deployed app's actual origin(s), e.g.
// cors({ origin: ['https://nutrix.app'] })
// The web app reads these from a report download (file name, short-history note).
app.use(cors({ exposedHeaders: ['Content-Disposition', 'X-Report-Notice'] }));
app.use(express.json());

app.get('/', (req, res) => {
  res.json({ message: 'NutriX API running' });
});

app.use('/api/auth', authRoutes);
app.use('/api/users', userRoutes);
app.use('/api/meals', mealRoutes);
app.use('/api/insights', insightsRoutes);
app.use('/api/chat', chatRoutes);
app.use('/api/foods', foodRoutes);
app.use('/api/exercise', exerciseRoutes);
app.use('/api/reminders', reminderRoutes);
app.use('/api/reports', reportRoutes);
app.use('/api/support', supportRoutes);

module.exports = app;
