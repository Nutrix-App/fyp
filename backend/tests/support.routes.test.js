// Help & Support messages (POST /api/support) are emailed to the NutriX team.
jest.mock('../utils/sendEmail', () => jest.fn());

const request = require('supertest');
const { connect, closeDatabase, clearDatabase } = require('./testDb');
const app = require('../app');
const User = require('../models/User');
const generateToken = require('../utils/generateToken');
const sendEmail = require('../utils/sendEmail');

beforeAll(async () => connect());
beforeEach(() => sendEmail.mockReset());
afterEach(async () => clearDatabase());
afterAll(async () => closeDatabase());

let counter = 0;
const createUser = async (name = 'Sara') => {
  counter += 1;
  const user = await User.create({ name, email: `help${counter}@nutrix.com`, password: 'irrelevant' });
  return { user, token: generateToken(user._id) };
};
const post = (token, body) =>
  request(app).post('/api/support').set('Authorization', `Bearer ${token}`).send(body);

const valid = {
  category: 'problem',
  message: 'The scan button does nothing on my phone.',
  appVersion: '1.0.0+1',
  platform: 'android',
};

test('401 without a token', async () => {
  expect((await request(app).post('/api/support').send(valid)).status).toBe(401);
  expect(sendEmail).not.toHaveBeenCalled();
});

test('emails the team, with the reply going to the user', async () => {
  const { user, token } = await createUser();
  const res = await post(token, valid);

  expect(res.status).toBe(200);
  expect(res.body.message).toBe(`Thanks! We got your message and will reply to ${user.email}.`);
  expect(sendEmail).toHaveBeenCalledTimes(1);
  const mail = sendEmail.mock.calls[0][0];
  expect(mail.to).toBe('nutrixapp.fyp@gmail.com');
  expect(mail.replyTo).toBe(user.email);
  expect(mail.subject).toBe('[NutriX] Problem report from Sara');
  expect(mail.html).toContain('The scan button does nothing on my phone.');
  expect(mail.html).toContain('1.0.0+1');
  expect(mail.html).toContain('android');
  expect(mail.html).toContain(user._id.toString());
});

test('the message and name are escaped, never sent as HTML', async () => {
  const { token } = await createUser('<b>Ali</b>');
  await post(token, { category: 'feedback', message: '<script>alert(1)</script> nice app' });
  const mail = sendEmail.mock.calls[0][0];
  expect(mail.subject).toBe('[NutriX] Feedback from <b>Ali</b>'); // subject is plain text
  expect(mail.html).not.toContain('<script>');
  expect(mail.html).toContain('&lt;script&gt;');
  expect(mail.html).toContain('&lt;b&gt;Ali&lt;/b&gt;');
  expect(mail.html).toContain('unknown'); // no app version / platform sent
});

test('400 for a missing or bad category, and for a too short or too long message', async () => {
  const { token } = await createUser();
  expect((await post(token, { ...valid, category: 'spam' })).status).toBe(400);
  const short = await post(token, { ...valid, message: '  hi   ' });
  expect(short.status).toBe(400);
  expect(short.body.errors[0].msg).toBe('Your message should be 10 to 2000 characters');
  expect((await post(token, { ...valid, message: 'x'.repeat(2001) })).status).toBe(400);
  expect(sendEmail).not.toHaveBeenCalled();
});

test('502 with the address to write to when the email cannot be sent', async () => {
  const { token } = await createUser();
  sendEmail.mockRejectedValueOnce(new Error('SMTP down'));
  const res = await post(token, valid);
  expect(res.status).toBe(502);
  expect(res.body.message).toContain('nutrixapp.fyp@gmail.com');
});

test('at most 5 messages an hour per account; another account is not affected', async () => {
  const a = await createUser();
  const b = await createUser();
  for (let i = 0; i < 5; i += 1) expect((await post(a.token, valid)).status).toBe(200);
  const blocked = await post(a.token, valid);
  expect(blocked.status).toBe(429);
  expect(blocked.body.message).toMatch(/several messages/);
  expect((await post(b.token, valid)).status).toBe(200);
});
