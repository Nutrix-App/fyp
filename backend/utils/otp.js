const crypto = require('crypto');

const OTP_EXPIRY_MINUTES = 10;

const generateOTP = () => {
  const otp = crypto.randomInt(100000, 1000000).toString(); // 6-digit
  const hashedOTP = crypto.createHash('sha256').update(otp).digest('hex');
  const expiresAt = new Date(Date.now() + OTP_EXPIRY_MINUTES * 60 * 1000);
  return { otp, hashedOTP, expiresAt };
};

const hashOTP = (otp) => crypto.createHash('sha256').update(otp).digest('hex');

module.exports = { generateOTP, hashOTP, OTP_EXPIRY_MINUTES };
