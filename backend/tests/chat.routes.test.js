// Mock the Gemini wrapper before app.js pulls in chatService.
jest.mock('../services/geminiClient', () => ({
  generateJson: jest.fn(),
  generateText: jest.fn(),
  MODEL: 'gemini-2.5-flash-test',
}));

const request = require('supertest');
const { connect, closeDatabase, clearDatabase } = require('./testDb');
const app = require('../app');
const User = require('../models/User');
const ChatConversation = require('../models/ChatConversation');
const generateToken = require('../utils/generateToken');
const geminiClient = require('../services/geminiClient');

beforeAll(async () => connect());
afterEach(async () => {
  await clearDatabase();
  jest.clearAllMocks();
});
afterAll(async () => closeDatabase());

const createUser = async (email = 'chat@nutrix.com') => {
  const user = await User.create({ name: 'Chat User', email, password: 'irrelevant' });
  return { user, token: generateToken(user._id) };
};

const createUserWithStats = async (email = 'chat-stats@nutrix.com', extra = {}) => {
  const user = await User.create({
    name: 'Chat User',
    email,
    password: 'irrelevant',
    weight: 68,
    height: 170,
    age: 25,
    targetWeight: 65,
    activityLevel: 'light',
    goal: 'lose_weight',
    ...extra,
  });
  return { user, token: generateToken(user._id) };
};

const mockClassify = (classification) => geminiClient.generateJson.mockResolvedValue(classification);

const mockGeminiOk = (reply = 'Theek lag raha hai — protein thoda barha lo.') => {
  geminiClient.generateJson.mockResolvedValue({
    intent: 'general-chitchat',
    dishNames: [],
    dateRange: null,
    needsMealData: false,
  });
  geminiClient.generateText.mockResolvedValue(reply);
};

describe('POST /api/chat', () => {
  test('401 without a token', async () => {
    const res = await request(app).post('/api/chat').send({ message: 'hi' });
    expect(res.status).toBe(401);
  });

  test('400 when message is missing/empty', async () => {
    const { token } = await createUser();
    const res = await request(app)
      .post('/api/chat')
      .set('Authorization', `Bearer ${token}`)
      .send({ message: '   ' });
    expect(res.status).toBe(400);
  });

  test('creates a new conversation when no conversationId is given', async () => {
    const { user, token } = await createUser();
    mockGeminiOk('Hello! Kaise madad karun?');

    const res = await request(app)
      .post('/api/chat')
      .set('Authorization', `Bearer ${token}`)
      .send({ message: 'Tell me something about protein' });

    expect(res.status).toBe(200);
    expect(res.body.reply).toBe('Hello! Kaise madad karun?');
    expect(res.body.conversationId).toBeDefined();

    const convo = await ChatConversation.findById(res.body.conversationId);
    expect(convo.userId.toString()).toBe(user._id.toString());
    expect(convo.title).toBe('Tell me something about protein');
    expect(convo.messages.map((m) => m.sender)).toEqual(['user', 'bot']);
    expect(convo.messages[1].text).toBe('Hello! Kaise madad karun?');
  });

  test('appends to an existing conversation when its id is passed', async () => {
    const { token } = await createUser();
    mockGeminiOk('reply one');

    const first = await request(app)
      .post('/api/chat')
      .set('Authorization', `Bearer ${token}`)
      .send({ message: 'first message' });

    mockGeminiOk('reply two');
    const second = await request(app)
      .post('/api/chat')
      .set('Authorization', `Bearer ${token}`)
      .send({ message: 'second message', conversationId: first.body.conversationId });

    expect(second.status).toBe(200);
    expect(second.body.conversationId).toBe(first.body.conversationId);

    const convo = await ChatConversation.findById(first.body.conversationId);
    expect(convo.messages).toHaveLength(4);
    expect(convo.messages.map((m) => m.text)).toEqual([
      'first message',
      'reply one',
      'second message',
      'reply two',
    ]);
  });

  test("404 for someone else's conversationId (not leaked as 403)", async () => {
    const { token: tokenA } = await createUser('a@nutrix.com');
    const { user: userB } = await createUser('b@nutrix.com');
    const theirConvo = await ChatConversation.create({
      userId: userB._id,
      title: 'private',
      messages: [],
    });

    mockGeminiOk();
    const res = await request(app)
      .post('/api/chat')
      .set('Authorization', `Bearer ${tokenA}`)
      .send({ message: 'sneaky', conversationId: theirConvo._id.toString() });

    expect(res.status).toBe(404);
  });

  test('502 (graceful) and nothing persisted when Gemini fails', async () => {
    const { token } = await createUser();
    geminiClient.generateJson.mockResolvedValue({
      intent: 'general-chitchat',
      dishNames: [],
      dateRange: null,
      needsMealData: false,
    });
    geminiClient.generateText.mockRejectedValue(new Error('gemini exploded'));

    const res = await request(app)
      .post('/api/chat')
      .set('Authorization', `Bearer ${token}`)
      .send({ message: 'anything' });

    expect(res.status).toBe(502);
    expect(res.body.message).toMatch(/couldn't respond/i);
    expect(await ChatConversation.countDocuments()).toBe(0);
  });

  test('503 when the API key is not configured', async () => {
    const { token } = await createUser();
    const err = new Error('GEMINI_API_KEY is not set');
    err.code = 'GEMINI_NOT_CONFIGURED';
    geminiClient.generateJson.mockRejectedValue(err); // classify swallows it...
    geminiClient.generateText.mockRejectedValue(err); // ...generate re-raises it

    const res = await request(app)
      .post('/api/chat')
      .set('Authorization', `Bearer ${token}`)
      .send({ message: 'anything' });

    expect(res.status).toBe(503);
  });
});

describe('GET /api/chat/conversations', () => {
  test('401 without a token', async () => {
    const res = await request(app).get('/api/chat/conversations');
    expect(res.status).toBe(401);
  });

  test('lists the caller\'s conversations newest-first with a preview', async () => {
    const { token } = await createUser();
    mockGeminiOk('older reply');
    await request(app)
      .post('/api/chat')
      .set('Authorization', `Bearer ${token}`)
      .send({ message: 'older chat' });

    mockGeminiOk('newer reply');
    await request(app)
      .post('/api/chat')
      .set('Authorization', `Bearer ${token}`)
      .send({ message: 'newer chat' });

    const res = await request(app)
      .get('/api/chat/conversations')
      .set('Authorization', `Bearer ${token}`);

    expect(res.status).toBe(200);
    expect(res.body.conversations).toHaveLength(2);
    expect(res.body.conversations[0].title).toBe('newer chat');
    expect(res.body.conversations[0].lastMessagePreview).toBe('newer reply');
    expect(res.body.conversations[0]).toHaveProperty('updatedAt');
  });

  test("does not list another user's conversations", async () => {
    const { token } = await createUser('mine@nutrix.com');
    const { user: other } = await createUser('other@nutrix.com');
    await ChatConversation.create({ userId: other._id, title: 'theirs', messages: [] });

    const res = await request(app)
      .get('/api/chat/conversations')
      .set('Authorization', `Bearer ${token}`);
    expect(res.body.conversations).toEqual([]);
  });
});

describe('GET /api/chat/conversations/:id', () => {
  test('returns the full message list for an owned conversation', async () => {
    const { token } = await createUser();
    mockGeminiOk('the reply');
    const created = await request(app)
      .post('/api/chat')
      .set('Authorization', `Bearer ${token}`)
      .send({ message: 'load me later' });

    const res = await request(app)
      .get(`/api/chat/conversations/${created.body.conversationId}`)
      .set('Authorization', `Bearer ${token}`);

    expect(res.status).toBe(200);
    expect(res.body.conversation.messages).toHaveLength(2);
    expect(res.body.conversation.messages[0]).toMatchObject({ sender: 'user', text: 'load me later' });
  });

  test('404 for a non-existent or unowned id', async () => {
    const { token } = await createUser();
    const res = await request(app)
      .get('/api/chat/conversations/64b7f9c2e1a2b3c4d5e6f7a8')
      .set('Authorization', `Bearer ${token}`);
    expect(res.status).toBe(404);
  });
});

describe('POST /api/chat — app_help intent', () => {
  test('answers a "how does the app work" question with no meal-data retrieval', async () => {
    const { token } = await createUser();
    mockClassify({
      intent: 'app_help',
      dishNames: [],
      dateRange: null,
      needsMealData: false,
    });
    geminiClient.generateText.mockResolvedValue(
      'Photo-scan EfficientNet se dish pehchanti hai, phir portion/calories nikalti hai.'
    );

    const res = await request(app)
      .post('/api/chat')
      .set('Authorization', `Bearer ${token}`)
      .send({ message: 'Photo se food kaise scan hota hai?' });

    expect(res.status).toBe(200);
    expect(res.body.reply).toContain('EfficientNet');

    // The feature-knowledge lives in the system prompt.
    const systemArg = geminiClient.generateText.mock.calls[0][0].system;
    expect(systemArg).toContain('Photo-based food logging');
  });
});

describe('POST /api/chat — profile_update flow (multi-turn confirmation)', () => {
  test('detect -> confirm-prompt -> user confirms -> backend actually updates', async () => {
    const { user, token } = await createUserWithStats();
    mockClassify({
      intent: 'profile_update',
      dishNames: [],
      dateRange: null,
      needsMealData: false,
      updateField: 'weight',
      updateValue: 70,
    });

    const first = await request(app)
      .post('/api/chat')
      .set('Authorization', `Bearer ${token}`)
      .send({ message: 'mera weight 70kg kar do' });

    expect(first.status).toBe(200);
    expect(first.body.reply).toContain('confirm kar dein');
    expect(first.body.reply).toContain('70');
    expect(geminiClient.generateText).not.toHaveBeenCalled(); // deterministic template, no 2nd Gemini call

    let stored = await User.findById(user._id);
    expect(stored.weight).toBe(68); // unchanged — still pending

    let convo = await ChatConversation.findById(first.body.conversationId);
    expect(convo.pendingConfirmation).toMatchObject({ field: 'weight', oldValue: 68, newValue: 70 });

    // Confirm — the classifier must NOT be called again for this turn.
    const classifyCallsBefore = geminiClient.generateJson.mock.calls.length;
    const second = await request(app)
      .post('/api/chat')
      .set('Authorization', `Bearer ${token}`)
      .send({ message: 'haan', conversationId: first.body.conversationId });

    expect(second.status).toBe(200);
    expect(second.body.reply).toContain('Ho gaya');
    expect(geminiClient.generateJson.mock.calls.length).toBe(classifyCallsBefore); // no re-classification

    stored = await User.findById(user._id);
    expect(stored.weight).toBe(70); // genuinely applied

    convo = await ChatConversation.findById(first.body.conversationId);
    expect(convo.pendingConfirmation).toBeNull();
    expect(convo.messages).toHaveLength(4);
  });

  test('user cancels ("nahi") — the update never happens', async () => {
    const { user, token } = await createUserWithStats('cancel@nutrix.com');
    mockClassify({
      intent: 'profile_update',
      updateField: 'weight',
      updateValue: 80,
      dishNames: [],
      dateRange: null,
      needsMealData: false,
    });

    const first = await request(app)
      .post('/api/chat')
      .set('Authorization', `Bearer ${token}`)
      .send({ message: 'weight 80 kar do' });

    const second = await request(app)
      .post('/api/chat')
      .set('Authorization', `Bearer ${token}`)
      .send({ message: 'nahi', conversationId: first.body.conversationId });

    expect(second.status).toBe(200);
    expect(second.body.reply).toBe('Theek hai, update nahi kiya.');

    const stored = await User.findById(user._id);
    expect(stored.weight).toBe(68); // untouched

    const convo = await ChatConversation.findById(first.body.conversationId);
    expect(convo.pendingConfirmation).toBeNull();
  });

  test('an out-of-bounds value is rejected up front — no confirmation offered', async () => {
    const { user, token } = await createUserWithStats('invalid@nutrix.com');
    mockClassify({
      intent: 'profile_update',
      updateField: 'weight',
      updateValue: 900,
      dishNames: [],
      dateRange: null,
      needsMealData: false,
    });

    const res = await request(app)
      .post('/api/chat')
      .set('Authorization', `Bearer ${token}`)
      .send({ message: 'weight 900kg kar do' });

    expect(res.status).toBe(200);
    expect(res.body.reply).toMatch(/nahi ho saka/);
    expect(geminiClient.generateText).not.toHaveBeenCalled();

    const stored = await User.findById(user._id);
    expect(stored.weight).toBe(68);

    const convo = await ChatConversation.findById(res.body.conversationId);
    expect(convo.pendingConfirmation).toBeNull();
  });

  test('an ambiguous reply keeps the confirmation pending across turns (state tracking)', async () => {
    const { user, token } = await createUserWithStats('multiturn@nutrix.com');
    mockClassify({
      intent: 'profile_update',
      updateField: 'height',
      updateValue: 175,
      dishNames: [],
      dateRange: null,
      needsMealData: false,
    });

    const first = await request(app)
      .post('/api/chat')
      .set('Authorization', `Bearer ${token}`)
      .send({ message: 'height 175 kar do' });

    const classifyCallsAfterFirst = geminiClient.generateJson.mock.calls.length;

    // An unrelated/ambiguous message while a confirmation is pending must
    // NOT be treated as a new query — it should just re-ask.
    const second = await request(app)
      .post('/api/chat')
      .set('Authorization', `Bearer ${token}`)
      .send({ message: 'kal batana', conversationId: first.body.conversationId });

    expect(second.status).toBe(200);
    expect(second.body.reply).toContain('Haan ya nahi');
    expect(geminiClient.generateJson.mock.calls.length).toBe(classifyCallsAfterFirst); // still no re-classification

    let convo = await ChatConversation.findById(first.body.conversationId);
    expect(convo.pendingConfirmation).toMatchObject({ field: 'height', newValue: 175 }); // still pending

    // Now actually confirm it.
    const third = await request(app)
      .post('/api/chat')
      .set('Authorization', `Bearer ${token}`)
      .send({ message: 'haan confirm', conversationId: first.body.conversationId });

    expect(third.body.reply).toContain('Ho gaya');
    const stored = await User.findById(user._id);
    expect(stored.height).toBe(175);

    convo = await ChatConversation.findById(first.body.conversationId);
    expect(convo.pendingConfirmation).toBeNull();
    expect(convo.messages).toHaveLength(6); // 3 user + 3 bot turns
  });
});

describe("POST /api/chat — today's workout", () => {
  const workout = { day: 3, focus: 'Cardio', minutes: 14, exercises: ['Marching in Place', 'Step Touch'] };
  const ask = async (body) => {
    const user = await User.create({ name: 'W', email: `w${Date.now()}${Math.random()}@nutrix.com`, password: 'x' });
    geminiClient.generateJson.mockResolvedValueOnce({ intent: 'workout_today' });
    return request(app)
      .post('/api/chat')
      .set('Authorization', `Bearer ${generateToken(user._id)}`)
      .send(body);
  };

  beforeEach(() => geminiClient.generateText.mockClear());

  test('lists the plan the app sent, without asking Gemini to write it', async () => {
    const res = await ask({ message: 'aaj kaunsi exercise karni hai?', workout });
    expect(res.status).toBe(200);
    expect(res.body.reply).toContain('Aaj ka workout (Day 3, Cardio, ~14 min)');
    expect(res.body.reply).toContain('• Step Touch');
    expect(geminiClient.generateText).not.toHaveBeenCalled();
  });

  test('says when today is already done, in English', async () => {
    const res = await ask({ message: 'what is my workout today?', workout: { ...workout, doneToday: true } });
    expect(res.body.reply).toContain("already done today's workout");
  });

  test('without the plan it sends the user to the Exercise tab', async () => {
    const res = await ask({ message: 'what exercise should I do today?' });
    expect(res.body.reply).toContain('Open the Exercise tab');
  });
});

describe('NutriBot rate limit', () => {
  test('31st message in 15 minutes from one account gets 429', async () => {
    const { token } = await createUser('limit@nutrix.com');
    let last;
    for (let i = 0; i < 31; i += 1) {
      // A greeting is answered by the fast path, so Gemini is never called.
      last = await request(app).post('/api/chat').set('Authorization', `Bearer ${token}`).send({ message: 'salam' });
    }
    expect(last.status).toBe(429);
    expect(last.body.message).toMatch(/lot of messages/);
  });
});
