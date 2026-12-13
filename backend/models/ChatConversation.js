const mongoose = require('mongoose');

// One NutriBot chat thread. Messages are stored inline (a conversation is
// small and always read/written as a whole) rather than in their own
// collection. `sender` is 'user' or 'bot'; nutrition facts in bot replies
// are generated per-request from the user's real meal logs (see
// services/chatService.js) — nothing here is a source of truth for
// nutrition data.
const chatMessageSchema = new mongoose.Schema(
  {
    sender: { type: String, enum: ['user', 'bot'], required: true },
    text: { type: String, required: true },
    timestamp: { type: Date, default: Date.now },
  },
  { _id: false }
);

// A profile-update NutriBot proposed but hasn't applied yet — set only
// when the user's own last message (a "yes"/"no"/anything-else reply is
// still pending) proposed a valid change. See services/chatService.js's
// profile-update confirmation flow. `null` = no pending update on this
// thread.
const pendingConfirmationSchema = new mongoose.Schema(
  {
    field: {
      type: String,
      enum: ['weight', 'height', 'age', 'targetWeight', 'activityLevel', 'goal'],
      required: true,
    },
    oldValue: { type: mongoose.Schema.Types.Mixed, default: null },
    newValue: { type: mongoose.Schema.Types.Mixed, required: true },
    // Language of the request ('en' | 'roman'), so a bare "ok" reply is
    // answered in the same language. Older pending docs have none -> roman.
    language: { type: String, enum: ['en', 'roman'], default: 'roman' },
  },
  { _id: false }
);

const chatConversationSchema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
    // Derived from the first user message (truncated) — kept editable-shaped
    // for a future "rename chat" feature, but nothing sets it after creation
    // yet.
    title: { type: String, required: true, trim: true, default: 'New chat' },
    messages: { type: [chatMessageSchema], default: [] },
    pendingConfirmation: { type: pendingConfirmationSchema, default: null },
  },
  { timestamps: true } // createdAt / updatedAt
);

// The conversation-list query: this user's threads, most recently updated
// first.
chatConversationSchema.index({ userId: 1, updatedAt: -1 });

module.exports = mongoose.model('ChatConversation', chatConversationSchema);
