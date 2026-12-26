// Reset password: a code is dropped after 5 wrong tries (per account, not per IP).
// Its own file: the route's IP limit (5 calls per 15 minutes) is per test file.
jest.mock('../utils/sendEmail');

const request = require('supertest');
const { connect, closeDatabase, clearDatabase } = require('./testDb');
const app = require('../app');
const User = require('../models/User');
const { hashOTP } = require('../utils/otp');

beforeAll(async () => connect());
afterEach(async () => clearDatabase());
afterAll(async () => closeDatabase());

test('5 wrong codes drop the code, so it has to be requested again', async () => {
  await User.create({
    name: 'Jane',
    email: 'jane@nutrix.com',
    password: 'irrelevant',
    resetPasswordOTP: hashOTP('123456'),
    resetPasswordOTPExpires: new Date(Date.now() + 10 * 60 * 1000),
  });
  const reset = (otp) =>
    request(app).post('/api/auth/reset-password').send({ email: 'jane@nutrix.com', otp, newPassword: 'NewPass123!' });

  for (let i = 1; i <= 4; i += 1) {
    const res = await reset('000000');
    expect(res.body.message).toBe('Invalid or expired OTP');
    expect((await User.findOne({ email: 'jane@nutrix.com' })).resetPasswordAttempts).toBe(i);
  }
  const fifth = await reset('000000');
  expect(fifth.status).toBe(400);
  expect(fifth.body.message).toBe('Too many wrong codes. Please request a new code.');
  const user = await User.findOne({ email: 'jane@nutrix.com' });
  expect(user.resetPasswordOTP).toBeNull();
  expect(user.resetPasswordAttempts).toBe(0);
});
