const { GoogleGenAI } = require('@google/genai');

// Thin wrapper around the Google Gemini SDK (@google/genai). Isolated in
// its own module so tests can `jest.mock('../services/geminiClient')` and
// never make a real API call.
//
// Model — UPDATED 2026-09-11 during live testing: gemini-2.5-flash returned
// a live 404 from Google's API ("no longer available to new users... use
// models/gemini-3.6-flash"). Swapped to gemini-3.6-flash, confirmed working
// against the real API (see CLAUDE.md's NutriBot section for the live
// verification). Keep an eye on this — Google's flash-tier model names
// rotate periodically, and whichever one is current is "fast + cheap,
// good enough for short nutrition chat turns".
// GEMINI_MODEL in .env can swap it (e.g. a faster "flash-lite" model)
// without a code change.
const MODEL = process.env.GEMINI_MODEL || 'gemini-3.6-flash';

let _client = null;

const getClient = () => {
  const apiKey = process.env.GEMINI_API_KEY;
  if (!apiKey) {
    const err = new Error('GEMINI_API_KEY is not set');
    err.code = 'GEMINI_NOT_CONFIGURED';
    throw err;
  }
  if (!_client) {
    _client = new GoogleGenAI({ apiKey });
  }
  return _client;
};

// Speed: the flash model "thinks" before answering unless told not to, and
// that thinking was most of NutriBot's wait. Short chat turns don't need it,
// so it is kept to the minimum. GEMINI_THINKING_LEVEL in .env can change it
// (MINIMAL, LOW, MEDIUM, HIGH, or OFF to send no setting). If the model
// refuses the setting, the call is retried once without it and the setting
// is dropped for the rest of the run.
const THINKING_LEVEL = (process.env.GEMINI_THINKING_LEVEL || 'MINIMAL').toUpperCase();
let thinkingSupported = THINKING_LEVEL !== 'OFF';

// Google answers 503 "high demand" now and then; one retry a second later
// usually gets through. Quota (429) and other errors are not retried.
const BUSY_RETRY_MS = Number(process.env.GEMINI_BUSY_RETRY_MS ?? 1000);
const isBusy = (err) => /\b503\b|UNAVAILABLE|high demand|overloaded/i.test(String(err && err.message));

const generate = async (config, prompt) => {
  const ai = getClient();
  const once = (cfg) => ai.models.generateContent({ model: MODEL, contents: prompt, config: cfg });
  const call = async (cfg) => {
    try {
      return await once(cfg);
    } catch (err) {
      if (!isBusy(err)) throw err;
      await new Promise((resolve) => setTimeout(resolve, BUSY_RETRY_MS));
      return once(cfg);
    }
  };
  if (!thinkingSupported) return call(config);
  try {
    return await call({ ...config, thinkingConfig: { thinkingLevel: THINKING_LEVEL } });
  } catch (err) {
    if (!/thinking/i.test(String(err && err.message))) throw err;
    console.warn('[gemini] thinking level not accepted, sending without it:', err.message);
    thinkingSupported = false;
    return call(config);
  }
};

/// Plain-text completion. `system` is the system instruction, `prompt` the
/// user turn. Returns the model's text (trimmed).
const generateText = async ({ system, prompt, temperature = 0.6 }) => {
  const res = await generate({ systemInstruction: system, temperature }, prompt);
  return (res.text || '').trim();
};

/// JSON completion — asks Gemini for `application/json` and parses it.
/// Throws if the response isn't valid JSON.
const generateJson = async ({ system, prompt, temperature = 0.2 }) => {
  const res = await generate(
    { systemInstruction: system, responseMimeType: 'application/json', temperature },
    prompt
  );
  const raw = (res.text || '').trim();
  try {
    return JSON.parse(raw);
  } catch (_e) {
    // Very occasionally the model wraps JSON in a ```json fence despite the
    // mime-type hint — strip and retry once.
    const stripped = raw.replace(/^```(?:json)?/i, '').replace(/```$/,'').trim();
    return JSON.parse(stripped);
  }
};

module.exports = { generateText, generateJson, MODEL };
