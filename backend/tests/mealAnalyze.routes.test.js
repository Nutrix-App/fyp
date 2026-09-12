// Mock the ml_service client before app.js pulls in mealController.js —
// same reasoning/pattern as chatService.test.js's geminiClient mock: no
// test here ever makes a real network call to ml_service.
jest.mock('../services/mlServiceClient', () => ({
  forwardToMlService: jest.fn(),
}));

const request = require('supertest');
const { connect, closeDatabase, clearDatabase } = require('./testDb');
const app = require('../app');
const User = require('../models/User');
const generateToken = require('../utils/generateToken');
const { forwardToMlService } = require('../services/mlServiceClient');

beforeAll(async () => connect());
afterEach(async () => {
  await clearDatabase();
  jest.clearAllMocks();
});
afterAll(async () => closeDatabase());

const createUserAndToken = async (email = 'analyze@nutrix.com') => {
  const user = await User.create({ name: 'Analyze User', email, password: 'irrelevant' });
  return { user, token: generateToken(user._id) };
};

// A minimal but genuinely-decodable 1x1 PNG, so multer's fileFilter sees a
// real "image/png" mimetype from the multipart part.
const tinyPng = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  'base64'
);

const analyzeResponse = () => ({
  dish: 'biryani',
  is_recognized: true,
  weight_grams: 300,
  calories: 495,
  carbs: 60,
  protein: 27,
  fats: 18,
  method_used: 'plate_calibrated',
  source: 'secondary_estimate',
  confidence: 92.4,
  portion_size: 'medium',
  food_ratio: 0.22,
  plate_detected: true,
});

describe('POST /api/meals/analyze', () => {
  test('401 without a token', async () => {
    const res = await request(app)
      .post('/api/meals/analyze')
      .attach('photo', tinyPng, { filename: 'food.png', contentType: 'image/png' });
    expect(res.status).toBe(401);
  });

  test('400 when no file is attached', async () => {
    const { token } = await createUserAndToken();
    const res = await request(app)
      .post('/api/meals/analyze')
      .set('Authorization', `Bearer ${token}`);
    expect(res.status).toBe(400);
    expect(forwardToMlService).not.toHaveBeenCalled();
  });

  test('400 when the attached file is not an image', async () => {
    const { token } = await createUserAndToken();
    const res = await request(app)
      .post('/api/meals/analyze')
      .set('Authorization', `Bearer ${token}`)
      .attach('photo', Buffer.from('not an image'), { filename: 'notes.txt', contentType: 'text/plain' });

    expect(res.status).toBe(400);
    expect(res.body.message).toMatch(/must be an image/i);
    expect(forwardToMlService).not.toHaveBeenCalled();
  });

  test('forwards the photo to ml_service and returns its response verbatim on success', async () => {
    const { token } = await createUserAndToken();
    forwardToMlService.mockResolvedValue({ status: 200, body: analyzeResponse() });

    const res = await request(app)
      .post('/api/meals/analyze')
      .set('Authorization', `Bearer ${token}`)
      .attach('photo', tinyPng, { filename: 'food.png', contentType: 'image/png' });

    expect(res.status).toBe(200);
    expect(res.body).toEqual(analyzeResponse());

    expect(forwardToMlService).toHaveBeenCalledTimes(1);
    const call = forwardToMlService.mock.calls[0][0];
    expect(Buffer.isBuffer(call.buffer)).toBe(true);
    expect(call.buffer.length).toBe(tinyPng.length);
    expect(call.mimetype).toBe('image/png');
    expect(call.filename).toBe('food.png');
  });

  test("passes through ml_service's own non-200 response unchanged (e.g. 422 no food detected)", async () => {
    const { token } = await createUserAndToken();
    forwardToMlService.mockResolvedValue({
      status: 422,
      body: { detail: 'No food detected in this photo. Please take a clear photo of a plate of food.' },
    });

    const res = await request(app)
      .post('/api/meals/analyze')
      .set('Authorization', `Bearer ${token}`)
      .attach('photo', tinyPng, { filename: 'food.png', contentType: 'image/png' });

    expect(res.status).toBe(422);
    expect(res.body).toEqual({
      detail: 'No food detected in this photo. Please take a clear photo of a plate of food.',
    });
  });

  test('passes through a 400 from ml_service (e.g. unreadable image) unchanged', async () => {
    const { token } = await createUserAndToken();
    forwardToMlService.mockResolvedValue({ status: 400, body: { detail: 'Could not read image file' } });

    const res = await request(app)
      .post('/api/meals/analyze')
      .set('Authorization', `Bearer ${token}`)
      .attach('photo', tinyPng, { filename: 'food.png', contentType: 'image/png' });

    expect(res.status).toBe(400);
    expect(res.body).toEqual({ detail: 'Could not read image file' });
  });

  test('503 with a clear message when ml_service is unreachable', async () => {
    const { token } = await createUserAndToken();
    const err = new Error('Could not reach the analysis service');
    err.code = 'ML_SERVICE_UNAVAILABLE';
    forwardToMlService.mockRejectedValue(err);

    const res = await request(app)
      .post('/api/meals/analyze')
      .set('Authorization', `Bearer ${token}`)
      .attach('photo', tinyPng, { filename: 'food.png', contentType: 'image/png' });

    expect(res.status).toBe(503);
    expect(res.body.message).toMatch(/could not reach/i);
  });

  test('a genuinely unexpected error from the client still surfaces (not swallowed as 503)', async () => {
    const { token } = await createUserAndToken();
    forwardToMlService.mockRejectedValue(new Error('boom'));

    const res = await request(app)
      .post('/api/meals/analyze')
      .set('Authorization', `Bearer ${token}`)
      .attach('photo', tinyPng, { filename: 'food.png', contentType: 'image/png' });

    // No app-level error handler is registered (matches the rest of this
    // codebase), so Express's default one takes over — the point of this
    // test is just that it's NOT silently reported as a clean 503.
    expect(res.status).toBe(500);
  });
});
