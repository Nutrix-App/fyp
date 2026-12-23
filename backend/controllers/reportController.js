const sendEmail = require('../utils/sendEmail');
const { ReportError, prepareReport, renderReportPdf, reportFileName, formatDay } = require('../services/reportService');

const escapeHtml = require('../utils/escapeHtml');

const handleReportError = (res, err) => {
  if (err instanceof ReportError) return res.status(err.status).json({ message: err.message });
  throw err;
};

// GET /api/reports/export?period=week|month|year — the diet report as a PDF.
const exportReport = async (req, res) => {
  let report;
  try {
    report = await prepareReport(req.user, req.query.period);
  } catch (err) {
    return handleReportError(res, err);
  }
  const pdf = await renderReportPdf(report);
  res.set({
    'Content-Type': 'application/pdf',
    'Content-Disposition': `attachment; filename="${reportFileName(report)}"`,
    'Content-Length': pdf.length,
  });
  // A shorter meal history than the period: the app shows this note too.
  if (report.notice) res.set('X-Report-Notice', encodeURIComponent(report.notice));
  return res.send(pdf);
};

// POST /api/reports/email { period } — the same PDF, emailed to the account's
// own address (never to an address from the request).
const emailReport = async (req, res) => {
  let report;
  try {
    report = await prepareReport(req.user, req.body.period);
  } catch (err) {
    return handleReportError(res, err);
  }
  const pdf = await renderReportPdf(report);
  const range = `${formatDay(report.fromDate)} - ${formatDay(report.toDate)}`;
  try {
    await sendEmail({
      to: req.user.email,
      subject: `Your NutriX diet report (${report.periodLabel})`,
      html:
        `<p>Hi ${escapeHtml(req.user.name)},</p>` +
        `<p>Your NutriX diet report for <b>${escapeHtml(report.periodLabel.toLowerCase())}</b> (${range}) is attached as a PDF.</p>` +
        '<p>Calories and macros are estimates, not medical advice.</p>' +
        '<p>- NutriX</p>',
      attachments: [{ filename: reportFileName(report), content: pdf, contentType: 'application/pdf' }],
    });
  } catch (err) {
    console.error('Report email failed:', err.message);
    return res
      .status(502)
      .json({ message: 'Could not send the email right now. Please try again, or use Download instead.' });
  }
  return res.json({ message: `Report sent to ${req.user.email}`, email: req.user.email, notice: report.notice ?? null });
};

module.exports = { exportReport, emailReport };
