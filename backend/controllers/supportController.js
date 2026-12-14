const sendEmail = require('../utils/sendEmail');
const escapeHtml = require('../utils/escapeHtml');

// Help & Support -> Contact us / Report a problem. The message is emailed to
// the NutriX team; "Reply" in that email goes to the user's own address.
const SUPPORT_EMAIL = process.env.SUPPORT_EMAIL || 'nutrixapp.fyp@gmail.com';

const CATEGORIES = {
  problem: 'Problem report',
  question: 'Question',
  feedback: 'Feedback',
};

const pktTime = (date) =>
  new Date(date.getTime() + 5 * 60 * 60 * 1000).toISOString().replace('T', ' ').slice(0, 16) + ' PKT';

// @route POST /api/support { category, message, appVersion?, platform? }
const sendSupportMessage = async (req, res) => {
  const { category, message, appVersion, platform } = req.body;
  const user = req.user;
  const label = CATEGORIES[category];
  const rows = [
    ['Type', label],
    ['From', `${user.name} <${user.email}>`],
    ['Account id', user._id.toString()],
    ['App version', appVersion || 'unknown'],
    ['Platform', platform || 'unknown'],
    ['Sent', pktTime(new Date())],
  ];
  try {
    await sendEmail({
      to: SUPPORT_EMAIL,
      replyTo: user.email,
      subject: `[NutriX] ${label} from ${user.name}`,
      html:
        '<table cellpadding="4">' +
        rows.map(([k, v]) => `<tr><td><b>${k}</b></td><td>${escapeHtml(v)}</td></tr>`).join('') +
        '</table>' +
        `<p style="white-space:pre-wrap">${escapeHtml(message)}</p>`,
    });
  } catch (err) {
    console.error('Support email failed:', err.message);
    return res.status(502).json({
      message: `Could not send your message right now. Please try again, or email us at ${SUPPORT_EMAIL}.`,
    });
  }
  return res.json({ message: `Thanks! We got your message and will reply to ${user.email}.` });
};

module.exports = { sendSupportMessage, SUPPORT_EMAIL, CATEGORIES };
