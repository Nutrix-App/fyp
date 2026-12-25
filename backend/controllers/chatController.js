const mongoose = require('mongoose');
const ChatConversation = require('../models/ChatConversation');
const User = require('../models/User');
const { plainReply } = require('../utils/plainReply');
const {
  respondToMessage,
  handleConfirmationResponse,
  handleMealConfirmation,
  confirmChoices,
  mealChoices,
  choiceButtons,
  handleRotiChoice,
} = require('../services/chatService');

// First user message, condensed, as the thread title.
const makeTitle = (message) => {
  const clean = String(message || '').trim().replace(/\s+/g, ' ');
  if (!clean) return 'New chat';
  return clean.length > 48 ? `${clean.slice(0, 47)}…` : clean;
};

const previewOf = (convo) => {
  if (!convo.messages.length) return '';
  const last = convo.messages[convo.messages.length - 1].text;
  return last.length > 120 ? `${last.slice(0, 119)}…` : last;
};

const conversationDetail = (c) => ({
  id: c._id,
  title: c.title,
  messages: c.messages.map((m) => ({ sender: m.sender, text: m.text, timestamp: m.timestamp })),
  createdAt: c.createdAt,
  updatedAt: c.updatedAt,
});

// Same "belongs to someone else looks identical to doesn't exist" rule as
// the meal endpoints — never distinguish 403 from 404.
const findOwnedConversation = async (id, userId) => {
  if (!mongoose.isValidObjectId(id)) return null;
  const convo = await ChatConversation.findById(id);
  if (!convo || convo.userId.toString() !== userId.toString()) return null;
  return convo;
};

// @route POST /api/chat   body: { message, conversationId? }
// Runs the RAG pipeline (classify -> retrieve real meal data -> generate),
// appends both the user message and the bot reply to the conversation
// (creating one if no id was given), and returns { reply, conversationId }.
const postChat = async (req, res) => {
  const { message, conversationId, workout } = req.body;

  let convo;
  if (conversationId) {
    convo = await findOwnedConversation(conversationId, req.user._id);
    if (!convo) return res.status(404).json({ message: 'Conversation not found' });
  } else {
    convo = new ChatConversation({
      userId: req.user._id,
      title: makeTitle(message),
      messages: [],
    });
  }

  // Multi-turn: a pending profile_update confirmation on this thread means
  // the NEXT message is interpreted ONLY as a yes/no response to it — never
  // as a new, unrelated query. This intercepts before intent-classification
  // even runs (no Gemini call at all for this turn), which is what actually
  // guarantees "the next message can't be misread as something else".
  if (convo.pendingConfirmation) {
    // Re-fetch the full user doc (not req.user, which excludes `password`
    // via projection) — the same "load fresh before saving" pattern
    // changeEmail/changePassword use, so an applied update's .save() never
    // trips required-field validation on an unselected path.
    const fullUser = await User.findById(req.user._id);
    const outcome = await handleConfirmationResponse({
      user: fullUser,
      pending: convo.pendingConfirmation,
      message,
    });
    const reply = plainReply(outcome.reply);
    convo.messages.push({ sender: 'user', text: message });
    convo.messages.push({ sender: 'bot', text: reply });
    const stillPending = outcome.clearPending ? null : convo.pendingConfirmation;
    convo.pendingConfirmation = stillPending;
    await convo.save();
    return res.status(200).json({
      reply,
      conversationId: convo._id,
      confirm: stillPending ? confirmChoices('profile', stillPending.language) : null,
    });
  }

  // Same rule for a meal waiting for yes/no. It is cleared (and saved)
  // before the meal is written, so a second "yes" can't log it twice.
  // Set when this message corrects a meal we had offered (see below).
  let correctsOffer = false;
  if (convo.pendingMeal) {
    const claimed = await ChatConversation.findOneAndUpdate(
      { _id: convo._id, pendingMeal: { $ne: null } },
      { $set: { pendingMeal: null } }
    );
    if (!claimed) return res.status(409).json({ message: 'That meal was already handled.' });
    const pending = claimed.pendingMeal.toObject();
    let outcome;
    try {
      outcome = await handleMealConfirmation({ user: req.user, pending, message });
    } catch (err) {
      await ChatConversation.updateOne({ _id: convo._id }, { $set: { pendingMeal: pending } });
      throw err;
    }
    if (!outcome.change) {
    const reply = plainReply(outcome.reply);
    convo.messages.push({ sender: 'user', text: message });
    convo.messages.push({ sender: 'bot', text: reply });
    // A swapped food ("paratha ki jagah puri") comes back as a new offer.
    const offer = outcome.pending || pending;
    convo.pendingMeal = outcome.clearPending ? null : offer;
    convo.markModified('pendingMeal');
    await convo.save();
    return res.status(200).json({
      reply,
      conversationId: convo._id,
      mealsLogged: Boolean(outcome.mealsLogged),
      confirm: outcome.clearPending ? null : mealChoices(offer),
    });
    }
    // A changed request: the old offer is gone, carry on as a new message.
    convo.pendingMeal = null;
    correctsOffer = true;
  }

  // "Which roti?" waiting: a roti picked (button or typed) finishes the request.
  if (convo.pendingChoice) {
    const choice = convo.pendingChoice;
    const next = await handleRotiChoice({ choice, message });
    convo.pendingChoice = null;
    convo.markModified('pendingChoice');
    if (next) {
      const reply = plainReply(next.reply);
      convo.messages.push({ sender: 'user', text: message });
      convo.messages.push({ sender: 'bot', text: reply });
      convo.pendingChoice = next.pendingChoice || null;
      convo.markModified('pendingChoice');
      convo.pendingMeal = next.pendingMeal || null;
      await convo.save();
      let confirm = null;
      if (next.pendingChoice) confirm = choiceButtons(next.pendingChoice);
      else if (next.pendingMeal) confirm = mealChoices(next.pendingMeal);
      return res.status(200).json({ reply, conversationId: convo._id, mealsLogged: false, confirm });
    }
  }

  const history = convo.messages.map((m) => ({ sender: m.sender, text: m.text }));

  let result;
  try {
    result = await respondToMessage({ userId: req.user._id, user: req.user, message, history, workout, correctsOffer });
  } catch (err) {
    if (err.code === 'GEMINI_NOT_CONFIGURED') {
      return res.status(503).json({
        message: 'NutriBot is not configured on the server yet.',
      });
    }
    console.error('[chat] Gemini failure:', err.message);
    return res.status(502).json({
      message: "NutriBot couldn't respond right now. Please try again in a moment.",
    });
  }

  const reply = plainReply(result.reply);
  convo.messages.push({ sender: 'user', text: message });
  convo.messages.push({ sender: 'bot', text: reply });
  convo.pendingConfirmation = result.pendingUpdate || null;
  convo.pendingMeal = result.pendingMeal || null;
  convo.pendingChoice = result.pendingChoice || null;
  convo.markModified('pendingChoice');
  await convo.save();

  let confirm = null;
  if (result.pendingChoice) confirm = choiceButtons(result.pendingChoice);
  else if (result.pendingMeal) confirm = mealChoices(result.pendingMeal);
  else if (result.pendingUpdate) confirm = confirmChoices('profile', result.pendingUpdate.language);
  res.status(200).json({ reply, conversationId: convo._id, mealsLogged: Boolean(result.mealsLogged), confirm });
};

// @route GET /api/chat/conversations
const getConversations = async (req, res) => {
  const convos = await ChatConversation.find({ userId: req.user._id })
    .sort({ updatedAt: -1 })
    .limit(50);

  res.status(200).json({
    conversations: convos.map((c) => ({
      id: c._id,
      title: c.title,
      lastMessagePreview: previewOf(c),
      messageCount: c.messages.length,
      updatedAt: c.updatedAt,
    })),
  });
};

// @route GET /api/chat/conversations/:id
const getConversation = async (req, res) => {
  const convo = await findOwnedConversation(req.params.id, req.user._id);
  if (!convo) return res.status(404).json({ message: 'Conversation not found' });
  res.status(200).json({ conversation: conversationDetail(convo) });
};

module.exports = { postChat, getConversations, getConversation, makeTitle };
