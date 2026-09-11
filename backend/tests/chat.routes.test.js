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
      .send({ message: 'Hi NutriBot' });

    expect(res.status).toBe(200);
    expect(res.body.reply).toBe('Hello! Kaise madad karun?');
    expect(res.body.conversationId).toBeDefined();

    const convo = await ChatConversation.findById(res.body.conversationId);
    expect(convo.userId.toString()).toBe(user._id.toString());
    expect(convo.title).toBe('Hi NutriBot');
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
