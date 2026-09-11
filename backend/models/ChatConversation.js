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

const chatConversationSchema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
    // Derived from the first user message (truncated) — kept editable-shaped
    // for a future "rename chat" feature, but nothing sets it after creation
    // yet.
    title: { type: String, required: true, trim: true, default: 'New chat' },
    messages: { type: [chatMessageSchema], default: [] },
  },
  { timestamps: true } // createdAt / updatedAt
);

// The conversation-list query: this user's threads, most recently updated
// first.
chatConversationSchema.index({ userId: 1, updatedAt: -1 });

module.exports = mongoose.model('ChatConversation', chatConversationSchema);
