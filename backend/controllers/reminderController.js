const ReminderList = require('../models/ReminderList');

const { MAX_REMINDERS, DEFAULT_REMINDERS, SETTING_KEYS } = ReminderList;

// Missing on lists saved before the settings existed -> on.
const settingsOf = (list) =>
  Object.fromEntries(SETTING_KEYS.map((key) => [key, list.settings?.[key] ?? true]));

// Sorted by time of day, so the app shows them in order.
const toResponse = (list) => ({
  reminders: [...list.reminders]
    .sort((a, b) => a.hour * 60 + a.minute - (b.hour * 60 + b.minute))
    .map((r) => ({
      id: r._id.toString(),
      mealType: r.mealType,
      hour: r.hour,
      minute: r.minute,
      enabled: r.enabled,
    })),
  settings: settingsOf(list),
});

// Lists made before the workout reminder existed get it once (OFF).
const addWorkoutDefault = async (list) => {
  if (list.workoutDefaultAdded) return list;
  const hasOne = list.reminders.some((r) => r.mealType === 'workout');
  if (!hasOne && list.reminders.length < MAX_REMINDERS) {
    list.reminders.push(DEFAULT_REMINDERS.find((r) => r.mealType === 'workout'));
  }
  list.workoutDefaultAdded = true;
  await list.save();
  return list;
};

// The user's list; created with the defaults (all OFF) on first use.
const findOrCreate = async (userId) => {
  const existing = await ReminderList.findOne({ userId });
  if (existing) return addWorkoutDefault(existing);
  try {
    return await ReminderList.create({ userId, reminders: DEFAULT_REMINDERS, workoutDefaultAdded: true });
  } catch (err) {
    // Two first requests at once: the other one created it.
    if (err.code === 11000) return ReminderList.findOne({ userId });
    throw err;
  }
};

// @route GET /api/reminders
const getReminders = async (req, res) => {
  res.json(toResponse(await findOrCreate(req.user._id)));
};

// @route POST /api/reminders
const addReminder = async (req, res) => {
  const list = await findOrCreate(req.user._id);
  if (list.reminders.length >= MAX_REMINDERS) {
    return res.status(400).json({ message: `You can have at most ${MAX_REMINDERS} reminders.` });
  }
  const { mealType, hour, minute, enabled = true } = req.body;
  list.reminders.push({ mealType, hour, minute, enabled });
  await list.save();
  const created = list.reminders[list.reminders.length - 1];
  res.status(201).json({ ...toResponse(list), createdId: created._id.toString() });
};

// @route PATCH /api/reminders/:id
// Turn on/off and/or change the time.
const updateReminder = async (req, res) => {
  const list = await findOrCreate(req.user._id);
  const reminder = list.reminders.id(req.params.id);
  if (!reminder) {
    return res.status(404).json({ message: 'Reminder not found' });
  }
  for (const field of ['enabled', 'hour', 'minute']) {
    if (req.body[field] !== undefined) reminder[field] = req.body[field];
  }
  await list.save();
  res.json(toResponse(list));
};

// @route DELETE /api/reminders/:id
const deleteReminder = async (req, res) => {
  const list = await findOrCreate(req.user._id);
  const reminder = list.reminders.id(req.params.id);
  if (!reminder) {
    return res.status(404).json({ message: 'Reminder not found' });
  }
  reminder.deleteOne();
  await list.save();
  res.json(toResponse(list));
};

// @route PUT /api/reminders/settings
// Any of notificationsEnabled / mealReminders / birthdayWish; the rest stay.
const updateSettings = async (req, res) => {
  const list = await findOrCreate(req.user._id);
  const settings = settingsOf(list);
  for (const key of SETTING_KEYS) {
    if (req.body[key] !== undefined) settings[key] = req.body[key];
  }
  list.settings = settings;
  await list.save();
  res.json(toResponse(list));
};

module.exports = { getReminders, addReminder, updateReminder, deleteReminder, updateSettings };
