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
const MODEL = 'gemini-3.6-flash';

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

/// Plain-text completion. `system` is the system instruction, `prompt` the
/// user turn. Returns the model's text (trimmed).
const generateText = async ({ system, prompt, temperature = 0.6 }) => {
  const ai = getClient();
  const res = await ai.models.generateContent({
    model: MODEL,
    contents: prompt,
    config: { systemInstruction: system, temperature },
  });
  return (res.text || '').trim();
};

/// JSON completion — asks Gemini for `application/json` and parses it.
/// Throws if the response isn't valid JSON.
const generateJson = async ({ system, prompt, temperature = 0.2 }) => {
  const ai = getClient();
  const res = await ai.models.generateContent({
    model: MODEL,
    contents: prompt,
    config: {
      systemInstruction: system,
      responseMimeType: 'application/json',
      temperature,
    },
  });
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
