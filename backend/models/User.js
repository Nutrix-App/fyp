const mongoose = require('mongoose');

const userSchema = new mongoose.Schema(
  {
    name: { type: String, required: true, trim: true },
    email: { type: String, required: true, unique: true, lowercase: true, trim: true },
    // Optional — Google-signin users (see googleId) have no password.
    password: { type: String, required: function () { return !this.googleId; } },

    // Google Sign-In — no `default`, so the field is genuinely absent
    // (not explicitly `null`) on password-only users. `sparse: true` only
    // excludes documents missing the field entirely from the unique
    // index — an explicit `null` (which `default: null` would produce)
    // still counts as a value and collides across users.
    googleId: { type: String, unique: true, sparse: true },

    // Setup — Identity
    gender: { type: String, enum: ['male', 'female', 'other'], default: null },
    age: { type: Number, default: null },
    // Calendar date (UTC midnight). When set, the age is worked out from it
    // (utils/age.js) so it stays right every year; also drives the
    // birthday wish.
    dateOfBirth: { type: Date, default: null },

    // Setup — Stats
    height: { type: Number, default: null }, // cm
    weight: { type: Number, default: null }, // kg
    activityLevel: {
      type: String,
      enum: ['sedentary', 'light', 'moderate', 'active'],
      default: null,
    },

    // Setup — Goal
    goal: {
      type: String,
      enum: ['lose_weight', 'maintain_weight', 'gain_weight'],
      default: null,
    },
    targetWeight: { type: Number, default: null }, // kg

    // How height/weight are shown (chosen in Setup, changeable from Profile).
    // The numbers above always stay in cm / kg.
    heightUnit: { type: String, enum: ['cm', 'ftin'], default: 'cm' },
    weightUnit: { type: String, enum: ['kg', 'lb'], default: 'kg' },

    // Edit Stats -> Daily Calorie Goal "CUSTOM". null = AUTO (worked out
    // from the stats). Used by Home, Insights and the Export Report.
    customCalorieGoal: { type: Number, default: null }, // kcal, 800-6000

    isSetupComplete: { type: Boolean, default: false },

    // Forgot-password (email OTP)
    resetPasswordOTP: { type: String, default: null }, // hashed OTP
    resetPasswordOTPExpires: { type: Date, default: null },
    // Wrong codes tried for the current OTP; at MAX_OTP_ATTEMPTS the code is dropped.
    resetPasswordAttempts: { type: Number, default: 0 },
  },
  { timestamps: true }
);

module.exports = mongoose.model('User', userSchema);
