// App-wide safety: JSON errors without details, security headers, proxy IPs.
const request = require('supertest');

const freshApp = (env = {}) => {
  let app;
  const saved = { ...process.env };
  Object.assign(process.env, env);
  jest.isolateModules(() => {
    app = require('../app');
  });
  process.env = saved;
  return app;
};

test('bad JSON and too-large bodies get a short JSON message, never a stack trace', async () => {
  const app = freshApp();
  const bad = await request(app).post('/api/auth/login').set('Content-Type', 'application/json').send('{"email":');
  expect(bad.status).toBe(400);
  expect(bad.body).toEqual({ message: 'The request body is not valid JSON.' });

  const big = await request(app)
    .post('/api/auth/login')
    .set('Content-Type', 'application/json')
    .send(JSON.stringify({ email: 'a@b.co', password: 'x'.repeat(200000) }));
  expect(big.status).toBe(413);
  expect(big.text).not.toMatch(/at |Error|<html/i);
});

test('an unknown address is a JSON 404', async () => {
  const res = await request(freshApp()).get('/api/nothing-here');
  expect(res.status).toBe(404);
  expect(res.body).toEqual({ message: 'Not found' });
});

test('security headers are set and Express is not named', async () => {
  const res = await request(freshApp()).get('/');
  expect(res.headers['x-powered-by']).toBeUndefined();
  expect(res.headers['x-content-type-options']).toBe('nosniff');
  expect(res.headers['x-frame-options']).toBeDefined();
});

// Adds GET /__ip just before the 404 and error handlers (after every other middleware).
const withIpProbe = (app) => {
  const probe = require('express').Router();
  probe.get('/__ip', (req, res) => res.json({ ip: req.ip }));
  const stack = app.router.stack;
  stack.splice(stack.length - 2, 0, ...probe.stack);
  return app;
};

test('X-Forwarded-For is ignored unless TRUST_PROXY is set', async () => {
  const res = await request(withIpProbe(freshApp())).get('/__ip').set('X-Forwarded-For', '203.0.113.7');
  expect(res.body.ip).toBeDefined();
  expect(res.body.ip).not.toBe('203.0.113.7');
});

test('behind a proxy (TRUST_PROXY=1) the real IP is used, without the port Azure may add', async () => {
  const app = withIpProbe(freshApp({ TRUST_PROXY: '1' }));
  const res = await request(app).get('/__ip').set('X-Forwarded-For', '203.0.113.7:51234');
  expect(res.body.ip).toBe('203.0.113.7');
});
