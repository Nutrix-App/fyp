// The Gemini wrapper asks for the least "thinking" (it was most of the wait),
// and still works if a model refuses that setting.
jest.mock('@google/genai', () => {
  const generateContent = jest.fn();
  return { GoogleGenAI: jest.fn(() => ({ models: { generateContent } })), generateContent };
});

const { generateContent } = require('@google/genai');

const load = () => {
  let client;
  jest.isolateModules(() => {
    client = require('../services/geminiClient');
  });
  return client;
};

beforeEach(() => {
  generateContent.mockReset();
  process.env.GEMINI_API_KEY = 'test-key';
  delete process.env.GEMINI_THINKING_LEVEL;
  process.env.GEMINI_BUSY_RETRY_MS = '0';
});

test('asks for minimal thinking by default', async () => {
  generateContent.mockResolvedValue({ text: ' hello ' });
  const client = load();
  expect(await client.generateText({ system: 's', prompt: 'p' })).toBe('hello');
  expect(generateContent.mock.calls[0][0].config.thinkingConfig).toEqual({ thinkingLevel: 'MINIMAL' });
});

test('retries once without the setting when the model refuses it, then stops sending it', async () => {
  generateContent
    .mockRejectedValueOnce(new Error('Thinking level is not supported for this model.'))
    .mockResolvedValue({ text: '{"intent":"app_help"}' });
  const client = load();

  expect(await client.generateJson({ system: 's', prompt: 'p' })).toEqual({ intent: 'app_help' });
  expect(generateContent).toHaveBeenCalledTimes(2);
  expect(generateContent.mock.calls[1][0].config.thinkingConfig).toBeUndefined();

  await client.generateText({ system: 's', prompt: 'p' });
  expect(generateContent.mock.calls[2][0].config.thinkingConfig).toBeUndefined();
});

test('other errors are not retried', async () => {
  generateContent.mockRejectedValue(new Error('quota exceeded'));
  const client = load();
  await expect(client.generateText({ system: 's', prompt: 'p' })).rejects.toThrow('quota exceeded');
  expect(generateContent).toHaveBeenCalledTimes(1);
});

test('GEMINI_THINKING_LEVEL=OFF sends no setting', async () => {
  process.env.GEMINI_THINKING_LEVEL = 'off';
  generateContent.mockResolvedValue({ text: 'x' });
  const client = load();
  await client.generateText({ system: 's', prompt: 'p' });
  expect(generateContent.mock.calls[0][0].config.thinkingConfig).toBeUndefined();
});

test('a busy model (503) is tried once more', async () => {
  generateContent
    .mockRejectedValueOnce(new Error('{"error":{"code":503,"message":"This model is currently experiencing high demand."}}'))
    .mockResolvedValue({ text: 'ok' });
  const client = load();
  expect(await client.generateText({ system: 's', prompt: 'p' })).toBe('ok');
  expect(generateContent).toHaveBeenCalledTimes(2);
});

test('still busy after the retry: the error comes through', async () => {
  generateContent.mockRejectedValue(new Error('503 UNAVAILABLE'));
  const client = load();
  await expect(client.generateText({ system: 's', prompt: 'p' })).rejects.toThrow('503');
  expect(generateContent).toHaveBeenCalledTimes(2);
});
