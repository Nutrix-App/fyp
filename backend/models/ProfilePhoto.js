const mongoose = require('mongoose');

// Image types the app may upload. Anything else (e.g. SVG, which can carry
// script) is refused, so the photo endpoint only ever serves plain images.
const PHOTO_TYPES = ['image/jpeg', 'image/png', 'image/webp', 'image/gif'];
const MAX_PHOTO_BYTES = 2 * 1024 * 1024; // 2MB; the app sends ~100-300KB

// One profile photo per user, kept out of the User document so /api/users/me
// stays small. The app resizes the photo before uploading.
const profilePhotoSchema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, unique: true },
    data: { type: Buffer, required: true },
    contentType: { type: String, enum: PHOTO_TYPES, required: true },
  },
  { timestamps: true }
);

const ProfilePhoto = mongoose.model('ProfilePhoto', profilePhotoSchema);
module.exports = ProfilePhoto;
module.exports.PHOTO_TYPES = PHOTO_TYPES;
module.exports.MAX_PHOTO_BYTES = MAX_PHOTO_BYTES;
