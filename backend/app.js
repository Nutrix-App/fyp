const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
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

// Security headers (nosniff, no framing, ...) and no "X-Powered-By: Express".
app.disable('x-powered-by');
// cross-origin: the web app (another origin) may still load the profile photo.
app.use(helmet({ crossOriginResourcePolicy: { policy: 'cross-origin' } }));

// Behind a hosting proxy (Azure App Service) the user's real IP is in
// X-Forwarded-For; rate limits need it, else every user shares one limit.
// Only trusted when TRUST_PROXY is set (e.g. 1 on Azure): on a direct
// connection that header can be faked to dodge the limits.
const trustProxy = process.env.TRUST_PROXY;
if (trustProxy) {
  app.set('trust proxy', /^\d+$/.test(trustProxy) ? Number(trustProxy) : trustProxy);
  // Azure can add the client's port ("1.2.3.4:5678"); a port that changes
  // per connection would give every request a new rate-limit key.
  app.use((req, res, next) => {
    const forwarded = req.headers['x-forwarded-for'];
    if (typeof forwarded === 'string') {
      req.headers['x-forwarded-for'] = forwarded
        .split(',')
        .map((part) => part.trim().replace(/^(\d{1,3}(?:\.\d{1,3}){3}):\d+$/, '$1').replace(/^\[([^\]]+)\](?::\d+)?$/, '$1'))
        .join(', ');
    }
    next();
  });
}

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

// Unknown address: a JSON 404, not Express's HTML page.
app.use((req, res) => {
  res.status(404).json({ message: 'Not found' });
});

// Every error ends as JSON with a plain message. The details (stack trace)
// are only logged on the server, never sent to the app.
// eslint-disable-next-line no-unused-vars
app.use((err, req, res, next) => {
  if (err.type === 'entity.parse.failed') {
    return res.status(400).json({ message: 'The request body is not valid JSON.' });
  }
  if (err.type === 'entity.too.large') {
    return res.status(413).json({ message: 'The request is too large.' });
  }
  const status = Number.isInteger(err.status) && err.status >= 400 && err.status < 500 ? err.status : 500;
  if (status === 500) console.error('[error]', err);
  return res.status(status).json({ message: status === 500 ? 'Something went wrong on the server.' : err.message });
});

module.exports = app;
