const mongoose = require('mongoose');

const userSchema = new mongoose.Schema(
  {
    name: { type: String, required: true, trim: true },
    email: { type: String, required: true, unique: true, lowercase: true, trim: true },
    // Optional — Google-signin users (see googleId) have no password.
    password: { type: String, required: function () { return !this.googleId; } },

    // Google Sign-In — sparse so multiple password-only users (googleId:
    // null) don't collide on the unique index.
    googleId: { type: String, default: null, unique: true, sparse: true },

    // Setup — Identity
    gender: { type: String, enum: ['male', 'female', 'other'], default: null },
    age: { type: Number, default: null },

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

    isSetupComplete: { type: Boolean, default: false },

    // Forgot-password (email OTP)
    resetPasswordOTP: { type: String, default: null }, // hashed OTP
    resetPasswordOTPExpires: { type: Date, default: null },
  },
  { timestamps: true }
);

module.exports = mongoose.model('User', userSchema);
