const request = require('supertest');
const bcrypt = require('bcryptjs');
const { connect, closeDatabase, clearDatabase } = require('./testDb');
const app = require('../app');
const User = require('../models/User');
const generateToken = require('../utils/generateToken');

beforeAll(async () => connect());
afterEach(async () => clearDatabase());
afterAll(async () => closeDatabase());

const createUserAndToken = async ({
  email = 'test@nutrix.com',
  password = 'Password123',
  googleOnly = false,
} = {}) => {
  const user = googleOnly
    ? await User.create({ name: 'Test User', email, googleId: `google-${email}` })
    : await User.create({
        name: 'Test User',
        email,
        password: await bcrypt.hash(password, 12),
      });
  return { user, token: generateToken(user._id) };
};

describe('PUT /api/users/email', () => {
  test('changes the email with correct current password', async () => {
    const { token } = await createUserAndToken({ email: 'old@nutrix.com', password: 'Password123' });

    const res = await request(app)
      .put('/api/users/email')
      .set('Authorization', `Bearer ${token}`)
      .send({ currentPassword: 'Password123', newEmail: 'new@nutrix.com' });

    expect(res.status).toBe(200);
    expect(res.body.user.email).toBe('new@nutrix.com');
    expect(res.body.user._id).toBeUndefined();
    expect(res.body.user.password).toBeUndefined();
  });

  test('rejects wrong current password with 401', async () => {
    const { token } = await createUserAndToken({ email: 'old2@nutrix.com', password: 'Password123' });

    const res = await request(app)
      .put('/api/users/email')
      .set('Authorization', `Bearer ${token}`)
      .send({ currentPassword: 'WrongPass1', newEmail: 'new2@nutrix.com' });

    expect(res.status).toBe(401);
  });

  test('rejects an email already taken by another account with 409', async () => {
    await createUserAndToken({ email: 'taken@nutrix.com', password: 'Password123' });
    const { token } = await createUserAndToken({ email: 'me@nutrix.com', password: 'Password123' });

    const res = await request(app)
      .put('/api/users/email')
      .set('Authorization', `Bearer ${token}`)
      .send({ currentPassword: 'Password123', newEmail: 'taken@nutrix.com' });

    expect(res.status).toBe(409);
  });

  test('rejects an invalid newEmail with 400', async () => {
    const { token } = await createUserAndToken({ email: 'valid@nutrix.com', password: 'Password123' });

    const res = await request(app)
      .put('/api/users/email')
      .set('Authorization', `Bearer ${token}`)
      .send({ currentPassword: 'Password123', newEmail: 'not-an-email' });

    expect(res.status).toBe(400);
  });

  test('rejects a Google-only account (no password) with 400', async () => {
    const { token } = await createUserAndToken({ email: 'g@nutrix.com', googleOnly: true });

    const res = await request(app)
      .put('/api/users/email')
      .set('Authorization', `Bearer ${token}`)
      .send({ currentPassword: 'anything', newEmail: 'newg@nutrix.com' });

    expect(res.status).toBe(400);
  });

  test('requires auth (no token) -> 401', async () => {
    const res = await request(app)
      .put('/api/users/email')
      .send({ currentPassword: 'Password123', newEmail: 'x@nutrix.com' });
    expect(res.status).toBe(401);
  });
});

describe('PUT /api/users/password', () => {
  test('changes the password with correct current password, and it works for a subsequent login-check', async () => {
    const { token, user } = await createUserAndToken({
      email: 'pw@nutrix.com',
      password: 'OldPassword1',
    });

    const res = await request(app)
      .put('/api/users/password')
      .set('Authorization', `Bearer ${token}`)
      .send({ currentPassword: 'OldPassword1', newPassword: 'NewPassword2' });

    expect(res.status).toBe(200);

    const updated = await User.findById(user._id);
    const matchesNew = await bcrypt.compare('NewPassword2', updated.password);
    const matchesOld = await bcrypt.compare('OldPassword1', updated.password);
    expect(matchesNew).toBe(true);
    expect(matchesOld).toBe(false);
  }, 15000);

  test('rejects wrong current password with 401', async () => {
    const { token } = await createUserAndToken({ email: 'pw2@nutrix.com', password: 'OldPassword1' });

    const res = await request(app)
      .put('/api/users/password')
      .set('Authorization', `Bearer ${token}`)
      .send({ currentPassword: 'WrongPassword', newPassword: 'NewPassword2' });

    expect(res.status).toBe(401);
  });

  test('rejects a too-short newPassword with 400', async () => {
    const { token } = await createUserAndToken({ email: 'pw3@nutrix.com', password: 'OldPassword1' });

    const res = await request(app)
      .put('/api/users/password')
      .set('Authorization', `Bearer ${token}`)
      .send({ currentPassword: 'OldPassword1', newPassword: 'short' });

    expect(res.status).toBe(400);
  });

  test('rejects a Google-only account (no password) with 400', async () => {
    const { token } = await createUserAndToken({ email: 'g2@nutrix.com', googleOnly: true });

    const res = await request(app)
      .put('/api/users/password')
      .set('Authorization', `Bearer ${token}`)
      .send({ currentPassword: 'anything', newPassword: 'NewPassword2' });

    expect(res.status).toBe(400);
  });

  test('requires auth (no token) -> 401', async () => {
    const res = await request(app)
      .put('/api/users/password')
      .send({ currentPassword: 'OldPassword1', newPassword: 'NewPassword2' });
    expect(res.status).toBe(401);
  });
});
