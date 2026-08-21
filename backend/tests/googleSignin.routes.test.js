// Mock google-auth-library before requiring app.js (which requires
// authController.js, which constructs an OAuth2Client at module scope).
const mockVerifyIdToken = jest.fn();
jest.mock('google-auth-library', () => ({
  OAuth2Client: jest.fn().mockImplementation(() => ({
    verifyIdToken: mockVerifyIdToken,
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
