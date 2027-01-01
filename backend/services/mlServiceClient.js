// Forwards a captured photo to ml_service's real `POST /analyze`
// (FastAPI, multipart/form-data, field name "file" — see
// ml_service/main.py, which this task must not touch) and hands back its
// response verbatim (status + body), no transformation. Isolated in its
// own module — same reasoning as backend/services/geminiClient.js for
// Gemini — so tests can `jest.mock('../services/mlServiceClient')` and
// never make a real network call to ml_service.
//
// Uses Node's built-in fetch/FormData/Blob (Node 18+ ships all three via
// undici) — no axios/node-fetch/form-data package needed.
// The app waits 60 s for this route (frontend MealService.analyzePhoto), so
// wait a little less here: a slow first photo (cold server) still gets its
// real answer instead of "Could not reach the analysis service".
const ANALYZE_TIMEOUT_MS = 50000;

/// [buffer] is the raw image bytes (from multer's memory storage —
/// req.file.buffer), [mimetype]/[filename] describe it to ml_service.
/// Throws an Error with `.code === 'ML_SERVICE_UNAVAILABLE'` if
/// ML_SERVICE_URL isn't configured, the request can't reach ml_service,
/// or its response body isn't valid JSON — the controller turns that into
/// a 503. Any other status ml_service itself returns (200 success, 400
/// bad image, 422 no-food-detected) is returned as-is for the controller
/// to pass straight through.
const forwardToMlService = async ({ buffer, mimetype, filename }) => {
  const baseUrl = process.env.ML_SERVICE_URL;
  if (!baseUrl) {
    const err = new Error('ML_SERVICE_URL is not configured');
    err.code = 'ML_SERVICE_UNAVAILABLE';
    throw err;
  }

  const form = new FormData();
  form.append('file', new Blob([buffer], { type: mimetype }), filename || 'photo.jpg');

  let response;
  try {
    // ml_service only answers the backend: the shared key (see ml_service/main.py).
    const key = process.env.ML_SERVICE_KEY;
    response = await fetch(`${baseUrl}/analyze`, {
      method: 'POST',
      body: form,
      headers: key ? { 'X-ML-Service-Key': key } : undefined,
      signal: AbortSignal.timeout(ANALYZE_TIMEOUT_MS),
    });
  } catch (err) {
    const wrapped = new Error('Could not reach the analysis service');
    wrapped.code = 'ML_SERVICE_UNAVAILABLE';
    throw wrapped;
  }

  let body;
  try {
    body = await response.json();
  } catch (err) {
    const wrapped = new Error('The analysis service returned an unexpected response');
    wrapped.code = 'ML_SERVICE_UNAVAILABLE';
    throw wrapped;
  }

  return { status: response.status, body };
};

module.exports = { forwardToMlService };
