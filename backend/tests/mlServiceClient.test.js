// The backend sends ml_service its shared key (ml_service/main.py checks it).
const { forwardToMlService } = require('../services/mlServiceClient');

const saved = { ...process.env };
afterEach(() => {
  process.env = { ...saved };
  delete global.fetch;
});

const fakeFetch = () => {
  global.fetch = jest.fn(async () => ({ status: 200, json: async () => ({ dish: 'biryani' }) }));
  return global.fetch;
};

test('the key goes in X-ML-Service-Key when ML_SERVICE_KEY is set', async () => {
  process.env.ML_SERVICE_URL = 'http://ml.example';
  process.env.ML_SERVICE_KEY = 'shared-key';
  const fetch = fakeFetch();
  const res = await forwardToMlService({ buffer: Buffer.from('x'), mimetype: 'image/jpeg', filename: 'a.jpg' });
  expect(res).toEqual({ status: 200, body: { dish: 'biryani' } });
  expect(fetch.mock.calls[0][0]).toBe('http://ml.example/analyze');
  expect(fetch.mock.calls[0][1].headers).toEqual({ 'X-ML-Service-Key': 'shared-key' });
});

test('no key set (a local run): no header', async () => {
  process.env.ML_SERVICE_URL = 'http://localhost:8000';
  delete process.env.ML_SERVICE_KEY;
  const fetch = fakeFetch();
  await forwardToMlService({ buffer: Buffer.from('x'), mimetype: 'image/jpeg' });
  expect(fetch.mock.calls[0][1].headers).toBeUndefined();
});
