const mongoose = require('mongoose');

// One document per user holding their meal reminders. It's created the
// first time the reminders are fetched, with the 4 default reminders all
// OFF — so no notification is ever sent unless the user turns one on.
// Deleting every reminder keeps the (empty) document, so the defaults
// never come back on their own.

const MEAL_TYPES = ['breakfast', 'lunch', 'dinner', 'snack'];
const MAX_REMINDERS = 20;

const reminderSchema = new mongoose.Schema({
  mealType: { type: String, enum: MEAL_TYPES, required: true },
  hour: { type: Number, min: 0, max: 23, required: true },
  minute: { type: Number, min: 0, max: 59, required: true },
  enabled: { type: Boolean, default: false },
});

const reminderListSchema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, unique: true },
    reminders: { type: [reminderSchema], default: [] },
  },
  { timestamps: true }
);

const DEFAULT_REMINDERS = [
  { mealType: 'breakfast', hour: 8, minute: 30, enabled: false },
  { mealType: 'lunch', hour: 13, minute: 0, enabled: false },
  { mealType: 'dinner', hour: 19, minute: 30, enabled: false },
  { mealType: 'snack', hour: 16, minute: 0, enabled: false },
];

module.exports = mongoose.model('ReminderList', reminderListSchema);
module.exports.MEAL_TYPES = MEAL_TYPES;
module.exports.MAX_REMINDERS = MAX_REMINDERS;
module.exports.DEFAULT_REMINDERS = DEFAULT_REMINDERS;
