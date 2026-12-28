const ProfilePhoto = require('../models/ProfilePhoto');

// The real type from the file's first bytes; the multipart header is only
// what the client claims. Returns null for anything we don't accept.
const detectImageType = (buf) => {
  if (!buf || buf.length < 12) return null;
  if (buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff) return 'image/jpeg';
  if (buf.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) return 'image/png';
  if (buf.toString('ascii', 0, 4) === 'RIFF' && buf.toString('ascii', 8, 12) === 'WEBP') return 'image/webp';
  const gif = buf.toString('ascii', 0, 6);
  if (gif === 'GIF87a' || gif === 'GIF89a') return 'image/gif';
  return null;
};

// @route PUT /api/users/me/photo   (multipart field "photo")
const uploadPhoto = async (req, res) => {
  if (!req.file) {
    return res.status(400).json({ message: 'A photo file is required (field name "photo")' });
  }
  const contentType = detectImageType(req.file.buffer);
  if (!contentType) {
    return res.status(400).json({ message: 'Photo must be a JPEG, PNG, WebP, or GIF image' });
  }
  const saved = await ProfilePhoto.findOneAndUpdate(
    { userId: req.user._id },
    { data: req.file.buffer, contentType },
    { upsert: true, new: true, setDefaultsOnInsert: true }
  );
  res.json({
    message: 'Profile photo saved',
    contentType: saved.contentType,
    size: saved.data.length,
    updatedAt: saved.updatedAt,
  });
};

// @route GET /api/users/me/photo — the image itself, or 204 (no body) if none.
// 204, not 404: "no photo yet" is a normal answer, and a 404 shows up as an
// error in the browser console on every Home load of the web app.
const getPhoto = async (req, res) => {
  const photo = await ProfilePhoto.findOne({ userId: req.user._id });
  if (!photo) {
    return res.status(204).end();
  }
  res.set({
    'Content-Type': photo.contentType,
    'Cache-Control': 'private, no-cache',
    'X-Content-Type-Options': 'nosniff',
  });
  res.send(photo.data);
};

// @route DELETE /api/users/me/photo
const deletePhoto = async (req, res) => {
  await ProfilePhoto.deleteOne({ userId: req.user._id });
  res.json({ message: 'Profile photo removed' });
};

module.exports = { uploadPhoto, getPhoto, deletePhoto, detectImageType };
