// Mock google-auth-library before requiring app.js (which requires
// authController.js, which constructs an OAuth2Client at module scope).
const mockVerifyIdToken = jest.fn();
const mockGetTokenInfo = jest.fn();
jest.mock('google-auth-library', () => ({
  OAuth2Client: jest.fn().mockImplementation(() => ({
    verifyIdToken: mockVerifyIdToken,
    getTokenInfo: mockGetTokenInfo,
  })),
}));

const request = require('supertest');
const bcrypt = require('bcryptjs');
const app = require('../app');
const User = require('../models/User');
const { connect, closeDatabase, clearDatabase } = require('./testDb');

beforeAll(async () => {
  await connect();
});

afterEach(async () => {
  await clearDatabase();
  mockVerifyIdToken.mockReset();
  mockGetTokenInfo.mockReset();
  if (global.fetch.mockRestore) global.fetch.mockRestore();
});

afterAll(async () => {
  await closeDatabase();
});

const mockGooglePayload = (payload) => {
  mockVerifyIdToken.mockResolvedValue({ getPayload: () => payload });
};

describe('POST /api/auth/google-signin', () => {
  it('creates a new user when no account exists for the email', async () => {
    mockGooglePayload({ sub: 'google-sub-1', email: 'new@example.com', name: 'New User' });

    const res = await request(app).post('/api/auth/google-signin').send({ idToken: 'fake' });

    expect(res.status).toBe(200);
    expect(res.body.token).toBeDefined();
    expect(res.body.user.email).toBe('new@example.com');

    const stored = await User.findOne({ email: 'new@example.com' });
    expect(stored.googleId).toBe('google-sub-1');
  });

  it('links Google sign-in to an existing password-based account with the same email', async () => {
    const existing = await User.create({
      name: 'Existing User',
      email: 'existing@example.com',
      password: await bcrypt.hash('SomePassword1', 12),
    });

    mockGooglePayload({ sub: 'google-sub-2', email: 'existing@example.com', name: 'Existing User' });

    const res = await request(app).post('/api/auth/google-signin').send({ idToken: 'fake' });

    expect(res.status).toBe(200);
    expect(res.body.user.id).toBe(String(existing._id));

    const stored = await User.findById(existing._id);
    expect(stored.googleId).toBe('google-sub-2');
    // The password-based login path must keep working after linking.
    expect(stored.password).toBeDefined();
  });

  it('reuses the linked account on a second Google sign-in for the same email', async () => {
    await User.create({
      name: 'Existing User',
      email: 'existing2@example.com',
      password: await bcrypt.hash('SomePassword1', 12),
    });

    mockGooglePayload({ sub: 'google-sub-3', email: 'existing2@example.com', name: 'Existing User' });
    const first = await request(app).post('/api/auth/google-signin').send({ idToken: 'fake' });
    expect(first.status).toBe(200);

    const second = await request(app).post('/api/auth/google-signin').send({ idToken: 'fake' });
    expect(second.status).toBe(200);
    expect(second.body.user.id).toBe(first.body.user.id);

    const count = await User.countDocuments({ email: 'existing2@example.com' });
    expect(count).toBe(1);
  });

  it('returns 401 for an invalid Google token', async () => {
    mockVerifyIdToken.mockRejectedValue(new Error('bad token'));

    const res = await request(app).post('/api/auth/google-signin').send({ idToken: 'invalid' });

    expect(res.status).toBe(401);
    expect(res.body.message).toBe('Invalid Google sign-in token');
  });
});

describe('POST /api/auth/google-signin with an access token (web)', () => {
  const CLIENT_ID = 'test-web-client-id';
  let previousClientId;

  beforeEach(() => {
    previousClientId = process.env.GOOGLE_WEB_CLIENT_ID;
    process.env.GOOGLE_WEB_CLIENT_ID = CLIENT_ID;
    jest.spyOn(global, 'fetch').mockResolvedValue({ ok: true, json: async () => ({ name: 'Web User' }) });
  });

  afterEach(() => {
    process.env.GOOGLE_WEB_CLIENT_ID = previousClientId;
  });

  const tokenInfo = (extra = {}) => ({
    aud: CLIENT_ID,
    sub: 'web-sub-1',
    email: 'web@example.com',
    email_verified: true,
    ...extra,
  });

  it('signs in with an access token issued to our client, creating the account', async () => {
    mockGetTokenInfo.mockResolvedValue(tokenInfo());

    const res = await request(app).post('/api/auth/google-signin').send({ accessToken: 'access-1' });

    expect(res.status).toBe(200);
    expect(res.body.token).toBeDefined();
    expect(res.body.user.email).toBe('web@example.com');
    expect(res.body.user.name).toBe('Web User');
    expect(mockVerifyIdToken).not.toHaveBeenCalled();
    expect(global.fetch).toHaveBeenCalledWith(
      'https://www.googleapis.com/oauth2/v3/userinfo',
      expect.objectContaining({ headers: { Authorization: 'Bearer access-1' } })
    );
    expect((await User.findOne({ email: 'web@example.com' })).googleId).toBe('web-sub-1');
  });

  it('accepts the string "true" Google really sends for email_verified', async () => {
    mockGetTokenInfo.mockResolvedValue(tokenInfo({ email_verified: 'true' }));

    const res = await request(app).post('/api/auth/google-signin').send({ accessToken: 'access-1' });

    expect(res.status).toBe(200);
  });

  it('rejects the string "false" for email_verified', async () => {
    mockGetTokenInfo.mockResolvedValue(tokenInfo({ email_verified: 'false' }));

    const res = await request(app).post('/api/auth/google-signin').send({ accessToken: 'access-1' });

    expect(res.status).toBe(401);
  });

  it('still signs in when the name lookup fails (falls back to the email)', async () => {
    mockGetTokenInfo.mockResolvedValue(tokenInfo());
    global.fetch.mockRejectedValue(new Error('offline'));

    const res = await request(app).post('/api/auth/google-signin').send({ accessToken: 'access-1' });

    expect(res.status).toBe(200);
    expect(res.body.user.name).toBe('web@example.com');
  });

  it('links to an existing password account with the same verified email', async () => {
    const existing = await User.create({
      name: 'Existing',
      email: 'web@example.com',
      password: await bcrypt.hash('SomePassword1', 12),
    });
    mockGetTokenInfo.mockResolvedValue(tokenInfo());

    const res = await request(app).post('/api/auth/google-signin').send({ accessToken: 'access-1' });

    expect(res.status).toBe(200);
    expect(res.body.user.id).toBe(String(existing._id));
    expect((await User.findById(existing._id)).googleId).toBe('web-sub-1');
  });

  it('rejects a token that was issued to a different app', async () => {
    mockGetTokenInfo.mockResolvedValue(tokenInfo({ aud: 'some-other-client' }));

    const res = await request(app).post('/api/auth/google-signin').send({ accessToken: 'access-1' });

    expect(res.status).toBe(401);
    expect(await User.countDocuments()).toBe(0);
  });

  it('rejects a token whose email is not verified', async () => {
    mockGetTokenInfo.mockResolvedValue(tokenInfo({ email_verified: false }));

    const res = await request(app).post('/api/auth/google-signin').send({ accessToken: 'access-1' });

    expect(res.status).toBe(401);
    expect(await User.countDocuments()).toBe(0);
  });

  it('rejects a token Google does not accept', async () => {
    mockGetTokenInfo.mockRejectedValue(new Error('Invalid Credentials'));

    const res = await request(app).post('/api/auth/google-signin').send({ accessToken: 'bad' });

    expect(res.status).toBe(401);
    expect(res.body.message).toBe('Invalid Google sign-in token');
  });

  it('needs an idToken or an accessToken', async () => {
    const res = await request(app).post('/api/auth/google-signin').send({});
    expect(res.status).toBe(400);
  });
});
