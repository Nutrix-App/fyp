const multer = require('multer');

const DEFAULT_MAX_BYTES = 10 * 1024 * 1024; // 10MB

// Memory storage — the file is forwarded to ml_service or saved in
// MongoDB; it's never written to disk here.
const makeUpload = (maxBytes) =>
  multer({
    storage: multer.memoryStorage(),
    limits: { fileSize: maxBytes },
    fileFilter: (req, file, cb) => {
      if (!file.mimetype || !file.mimetype.startsWith('image/')) {
        return cb(new Error('NOT_AN_IMAGE'));
      }
      cb(null, true);
    },
  });

/// Wraps `upload.single(fieldName)` so a bad upload (wrong file type, or
/// over the size limit) responds with a clean 400 instead of falling
/// through to Express's default (500-ish) error handling — multer reports
/// both failure modes via the callback's `err`, not by throwing
/// synchronously, so this can't just be used as `upload.single(...)`
/// directly in a route's middleware list. [maxBytes] defaults to 10MB.
const uploadSinglePhoto = (fieldName, { maxBytes = DEFAULT_MAX_BYTES } = {}) => {
  const upload = makeUpload(maxBytes);
  const limitLabel = `${Math.round(maxBytes / (1024 * 1024))}MB`;
  return (req, res, next) => upload.single(fieldName)(req, res, (err) => {
    if (!err) return next();
    if (err.code === 'LIMIT_FILE_SIZE') {
      return res.status(400).json({ message: `Photo must be ${limitLabel} or smaller` });
    }
    if (err.message === 'NOT_AN_IMAGE') {
      return res.status(400).json({ message: 'File must be an image' });
    }
    return res.status(400).json({ message: 'Could not process the uploaded file' });
  });
};

module.exports = { uploadSinglePhoto };
