// Forgot password: an email with no account is told so (404), on the same screen.
jest.mock('../utils/sendEmail');

const request = require('supertest');
const { connect, closeDatabase, clearDatabase } = require('./testDb');
const app = require('../app');
const User = require('../models/User');
const sendEmail = require('../utils/sendEmail');

beforeAll(async () => connect());
afterEach(async () => {
  sendEmail.mockReset();
  await clearDatabase();
});
afterAll(async () => closeDatabase());

test('a registered email gets a code', async () => {
  await User.create({ name: 'Jane', email: 'jane@nutrix.com', password: 'irrelevant' });
  const res = await request(app).post('/api/auth/forgot-password').send({ email: 'jane@nutrix.com' });
  expect(res.status).toBe(200);
  expect(res.body.message).toBe('We sent a code to your email.');
  expect(sendEmail).toHaveBeenCalledTimes(1);
  expect((await User.findOne({ email: 'jane@nutrix.com' })).resetPasswordOTP).toBeTruthy();
});

test('an email with no account gets 404 and a clear message, and no email is sent', async () => {
  const res = await request(app).post('/api/auth/forgot-password').send({ email: 'nobody@nutrix.com' });
  expect(res.status).toBe(404);
  expect(res.body.message).toBe("This email isn't registered with NutriX. Enter the email you signed up with.");
  expect(sendEmail).not.toHaveBeenCalled();
});
