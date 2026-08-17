require('dotenv').config();
const express = require('express');
const cors = require('cors');
const connectDB = require('./config/db');
const authRoutes = require('./routes/authRoutes');
const userRoutes = require('./routes/userRoutes');

const app = express();

connectDB();

// Dev: allow all origins so the Flutter app can hit this from any device/emulator.
// Production TODO: restrict to the deployed app's actual origin(s), e.g.
// cors({ origin: ['https://nutrix.app'] })
app.use(cors());
app.use(express.json());

app.get('/', (req, res) => {
  res.json({ message: 'NutriX API running' });
});

app.use('/api/auth', authRoutes);
app.use('/api/users', userRoutes);

const PORT = process.env.PORT || 5000;
app.listen(PORT, () => {
  console.log(`Server running on port ${PORT}`);
});
