const multer = require('multer');

// Memory storage — the file only ever needs to be forwarded to
// ml_service as multipart/form-data; it's never written to disk here.
const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 10 * 1024 * 1024 }, // 10MB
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
/// directly in a route's middleware list.
const uploadSinglePhoto = (fieldName) => (req, res, next) => {
  upload.single(fieldName)(req, res, (err) => {
    if (!err) return next();
    if (err.code === 'LIMIT_FILE_SIZE') {
      return res.status(400).json({ message: 'Photo must be 10MB or smaller' });
    }
    if (err.message === 'NOT_AN_IMAGE') {
      return res.status(400).json({ message: 'File must be an image' });
    }
    return res.status(400).json({ message: 'Could not process the uploaded file' });
  });
};

module.exports = { uploadSinglePhoto };
