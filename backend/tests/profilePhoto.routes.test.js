// Profile photo stored in MongoDB (/api/users/me/photo).
const request = require('supertest');
const { connect, closeDatabase, clearDatabase } = require('./testDb');
const app = require('../app');
const User = require('../models/User');
const ProfilePhoto = require('../models/ProfilePhoto');
const generateToken = require('../utils/generateToken');
const { detectImageType } = require('../controllers/profilePhotoController');

beforeAll(async () => connect());
afterEach(async () => clearDatabase());
afterAll(async () => closeDatabase());

let counter = 0;
const createUser = async () => {
  counter += 1;
  const user = await User.create({ name: 'Pic', email: `pic${counter}@nutrix.com`, password: 'irrelevant' });
  return { user, token: generateToken(user._id) };
};
const auth = (req, token) => req.set('Authorization', `Bearer ${token}`);

// Smallest real headers for each type, padded so they are "files".
const JPEG = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(60, 1)]);
const PNG = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), Buffer.alloc(60, 2)]);
const SVG = Buffer.from('<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>');

const upload = (token, buffer, filename = 'me.jpg', contentType = 'image/jpeg') =>
  auth(request(app).put('/api/users/me/photo'), token).attach('photo', buffer, { filename, contentType });

describe('profile photo', () => {
  test('401 without a token', async () => {
    expect((await request(app).get('/api/users/me/photo')).status).toBe(401);
    expect((await request(app).put('/api/users/me/photo')).status).toBe(401);
  });

  test('204 (no body) when the user has no photo', async () => {
    const { token } = await createUser();
    const res = await auth(request(app).get('/api/users/me/photo'), token);
    expect(res.status).toBe(204);
    expect(res.body).toEqual({});
  });

  test('upload then fetch returns the same bytes and type', async () => {
    const { token } = await createUser();
    const put = await upload(token, JPEG);
    expect(put.status).toBe(200);
    expect(put.body).toMatchObject({ contentType: 'image/jpeg', size: JPEG.length });

    const get = await auth(request(app).get('/api/users/me/photo'), token).buffer(true);
    expect(get.status).toBe(200);
    expect(get.headers['content-type']).toBe('image/jpeg');
    expect(get.headers['x-content-type-options']).toBe('nosniff');
    expect(Buffer.from(get.body).equals(JPEG)).toBe(true);
  });

  test('uploading again replaces the photo (one per user)', async () => {
    const { user, token } = await createUser();
    await upload(token, JPEG);
    const put = await upload(token, PNG, 'me.png', 'image/png');
    expect(put.body.contentType).toBe('image/png');
    expect(await ProfilePhoto.countDocuments({ userId: user._id })).toBe(1);
  });

  test('the type comes from the file bytes, not the claimed header', async () => {
    const { token } = await createUser();
    const put = await upload(token, PNG, 'me.jpg', 'image/jpeg');
    expect(put.body.contentType).toBe('image/png');
  });

  test('refuses SVG and other non-photo files', async () => {
    const { token } = await createUser();
    const svg = await upload(token, SVG, 'x.svg', 'image/svg+xml');
    expect(svg.status).toBe(400);
    expect(svg.body.message).toMatch(/JPEG, PNG, WebP, or GIF/);

    const text = await upload(token, Buffer.from('hello'), 'x.txt', 'text/plain');
    expect(text.status).toBe(400);
  });

  test('refuses a file over 2MB', async () => {
    const { token } = await createUser();
    const big = Buffer.concat([JPEG, Buffer.alloc(2 * 1024 * 1024)]);
    const res = await upload(token, big);
    expect(res.status).toBe(400);
    expect(res.body.message).toBe('Photo must be 2MB or smaller');
  });

  test('400 without a file', async () => {
    const { token } = await createUser();
    const res = await auth(request(app).put('/api/users/me/photo'), token);
    expect(res.status).toBe(400);
  });

  test('a user only ever sees their own photo', async () => {
    const a = await createUser();
    const b = await createUser();
    await upload(a.token, JPEG);
    expect((await auth(request(app).get('/api/users/me/photo'), b.token)).status).toBe(204);
  });

  test('DELETE removes it', async () => {
    const { token } = await createUser();
    await upload(token, JPEG);
    const del = await auth(request(app).delete('/api/users/me/photo'), token);
    expect(del.status).toBe(200);
    expect((await auth(request(app).get('/api/users/me/photo'), token)).status).toBe(204);
  });

  test('deleting the account deletes the photo', async () => {
    const { user, token } = await createUser();
    await upload(token, JPEG);
    await auth(request(app).delete('/api/users/me'), token);
    expect(await ProfilePhoto.countDocuments({ userId: user._id })).toBe(0);
  });

  test('detectImageType recognises WebP and GIF', () => {
    const webp = Buffer.concat([Buffer.from('RIFF'), Buffer.alloc(4), Buffer.from('WEBP'), Buffer.alloc(8)]);
    expect(detectImageType(webp)).toBe('image/webp');
    expect(detectImageType(Buffer.concat([Buffer.from('GIF89a'), Buffer.alloc(10)]))).toBe('image/gif');
    expect(detectImageType(Buffer.alloc(4))).toBeNull();
  });
});
