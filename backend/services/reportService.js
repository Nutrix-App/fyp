// Diet report (Export Report): the user's profile + what they ate over a
// period, as a PDF. The same PDF is downloaded (GET /api/reports/export) or
// emailed to the account's address (POST /api/reports/email).
//
// buildReport() collects the numbers (pure, unit-tested); renderReportPdf()
// only draws them.
//
// Month / year need enough meal history: counted from the FIRST logged meal
// (user's decision, 2026-12-14). A week is always allowed.

const PDFDocument = require('pdfkit');

const MealLog = require('../models/MealLog');
const { effectiveAge, toDateOnlyString } = require('../utils/age');
const { goalsForUser } = require('../utils/healthMetrics');
const { formatHeight, formatWeight } = require('../utils/units');
const { todayInPkt, pktDayRange, pktDateStringFor, PKT_OFFSET_MS } = require('../utils/pktDate');

const DAY_MS = 24 * 60 * 60 * 1000;

const PERIODS = {
  week: { days: 7, label: 'Last 7 days', noun: 'weekly' },
  month: { days: 30, label: 'Last 30 days', noun: 'monthly' },
  year: { days: 365, label: 'Last 12 months', noun: 'yearly' },
};

const MEAL_TYPES = ['breakfast', 'lunch', 'dinner', 'snack'];
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

const ACTIVITY_LABELS = {
  sedentary: 'Sedentary',
  light: 'Light',
  moderate: 'Moderate',
  active: 'Active',
};
const GOAL_LABELS = {
  lose_weight: 'Lose weight',
  maintain_weight: 'Maintain weight',
  gain_weight: 'Gain weight',
};

class ReportError extends Error {
  constructor(message, status = 422) {
    super(message);
    this.status = status;
  }
}

/// "2026-12-14" -> "14 Dec 2026".
const formatDay = (dateStr) => {
  const [y, m, d] = dateStr.split('-').map(Number);
  return `${d} ${MONTHS[m - 1]} ${y}`;
};

/// Whole PKT calendar days from `fromStr` to `toStr` (both YYYY-MM-DD).
const daysBetween = (fromStr, toStr) => Math.round((pktDayRange(toStr).start - pktDayRange(fromStr).start) / DAY_MS);

const addDays = (dateStr, n) => pktDateStringFor(new Date(pktDayRange(dateStr).start.getTime() + n * DAY_MS));

const SPANS = { week: '7 days', month: '30 days', year: '12 months' };

/// A note when the user's meal history is shorter than [period], else null.
/// The report is made all the same, from the meals there are: the note says
/// so in the app and at the top of the PDF. History counts the first meal's
/// day and today (both included).
const historyNotice = (period, firstMealDay, today) => {
  if (!firstMealDay) return "You haven't logged any meals yet, so this report has no meals in it.";
  const historyDays = daysBetween(firstMealDay, today) + 1;
  if (historyDays >= PERIODS[period].days) return null;
  const n = `${historyDays} ${historyDays === 1 ? 'day' : 'days'}`;
  return `Your meal history starts ${formatDay(firstMealDay)} (${n}), so this report covers those ${n}, not the full ${SPANS[period]}.`;
};

const round1 = (n) => Math.round(n * 10) / 10;

const bmiCategory = (bmi) => {
  if (bmi < 18.5) return 'Underweight';
  if (bmi < 25) return 'Healthy';
  if (bmi < 30) return 'Overweight';
  return 'Obese';
};

const sumNutrition = (meals) =>
  meals.reduce(
    (t, m) => ({
      calories: t.calories + (m.calories || 0),
      protein: t.protein + (m.protein || 0),
      carbs: t.carbs + (m.carbs || 0),
      fats: t.fats + (m.fats || 0),
    }),
    { calories: 0, protein: 0, carbs: 0, fats: 0 }
  );

/// All the report's numbers. [meals] are the period's MealLog documents (or
/// plain objects with the same fields), any order.
const buildReport = ({ user, meals, period, today = todayInPkt(), generatedAt = new Date() }) => {
  const { days, label } = PERIODS[period];
  const fromDate = addDays(today, -(days - 1));

  const heightCm = user.height ?? null;
  const weightKg = user.weight ?? null;
  const bmi = heightCm && weightKg ? round1(weightKg / (heightCm / 100) ** 2) : null;
  const goals = goalsForUser(user);

  const sorted = [...meals].sort((a, b) => new Date(a.loggedAt) - new Date(b.loggedAt));
  const rows = sorted.map((m) => {
    const at = new Date(m.loggedAt);
    const pkt = new Date(at.getTime() + PKT_OFFSET_MS);
    return {
      date: pktDateStringFor(at),
      time: pkt.toISOString().slice(11, 16),
      mealType: m.mealType,
      dishName: m.dishName,
      grams: Math.round(m.estimatedGrams || 0),
      calories: Math.round(m.calories || 0),
      protein: round1(m.protein || 0),
      carbs: round1(m.carbs || 0),
      fats: round1(m.fats || 0),
    };
  });

  // Day by day (only days with meals).
  const byDay = new Map();
  for (const r of rows) {
    if (!byDay.has(r.date)) byDay.set(r.date, []);
    byDay.get(r.date).push(r);
  }
  const dayRows = [...byDay.entries()].map(([date, list]) => {
    const t = sumNutrition(list);
    return {
      date,
      mealCount: list.length,
      calories: Math.round(t.calories),
      protein: Math.round(t.protein),
      carbs: Math.round(t.carbs),
      fats: Math.round(t.fats),
      overGoal: goals ? t.calories > goals.calorieGoal : null,
    };
  });

  const totals = sumNutrition(rows);
  const daysLogged = dayRows.length;
  const avg = (n) => (daysLogged ? Math.round(n / daysLogged) : 0);

  const byMealType = MEAL_TYPES.map((type) => {
    const list = rows.filter((r) => r.mealType === type);
    return { mealType: type, count: list.length, calories: Math.round(sumNutrition(list).calories) };
  });

  const foods = new Map();
  for (const r of rows) {
    const key = r.dishName.trim().toLowerCase();
    const f = foods.get(key) || { name: r.dishName.trim(), count: 0, calories: 0 };
    f.count += 1;
    f.calories += r.calories;
    foods.set(key, f);
  }
  const topFoods = [...foods.values()]
    .sort((a, b) => b.count - a.count || b.calories - a.calories || a.name.localeCompare(b.name))
    .slice(0, 10);

  // Month by month — yearly report only.
  let monthRows = null;
  if (period === 'year') {
    const byMonth = new Map();
    for (const d of dayRows) {
      const key = d.date.slice(0, 7);
      const m = byMonth.get(key) || { month: key, daysLogged: 0, mealCount: 0, calories: 0 };
      m.daysLogged += 1;
      m.mealCount += d.mealCount;
      m.calories += d.calories;
      byMonth.set(key, m);
    }
    monthRows = [...byMonth.values()].map((m) => {
      const [y, mo] = m.month.split('-').map(Number);
      return {
        month: `${MONTHS[mo - 1]} ${y}`,
        daysLogged: m.daysLogged,
        mealCount: m.mealCount,
        avgCalories: Math.round(m.calories / m.daysLogged),
      };
    });
  }

  return {
    period,
    periodLabel: label,
    fromDate,
    toDate: today,
    generatedAt,
    profile: {
      name: user.name,
      email: user.email,
      age: effectiveAge(user),
      dateOfBirth: user.dateOfBirth ? toDateOnlyString(user.dateOfBirth) : null,
      gender: user.gender ?? null,
      heightCm,
      weightKg,
      targetWeightKg: user.targetWeight ?? null,
      heightUnit: user.heightUnit || 'cm',
      weightUnit: user.weightUnit || 'kg',
      bmi,
      bmiCategory: bmi == null ? null : bmiCategory(bmi),
      activityLevel: user.activityLevel ?? null,
      goal: user.goal ?? null,
    },
    goals,
    summary: {
      totalDays: days,
      daysLogged,
      mealCount: rows.length,
      totals: {
        calories: Math.round(totals.calories),
        protein: Math.round(totals.protein),
        carbs: Math.round(totals.carbs),
        fats: Math.round(totals.fats),
      },
      averagePerLoggedDay: {
        calories: avg(totals.calories),
        protein: avg(totals.protein),
        carbs: avg(totals.carbs),
        fats: avg(totals.fats),
      },
      daysOverGoal: goals ? dayRows.filter((d) => d.overGoal).length : null,
    },
    byMealType,
    topFoods,
    monthRows,
    dayRows,
    meals: rows,
  };
};

/// Loads the user's meals for [period] and builds the report. A meal history
/// shorter than the period does not stop it: the report gets a `notice`.
const prepareReport = async (user, period, today = todayInPkt()) => {
  if (!PERIODS[period]) throw new ReportError('period must be week, month or year', 400);

  const first = await MealLog.findOne({ userId: user._id }).sort({ loggedAt: 1 }).select('loggedAt').lean();
  const firstMealDay = first ? pktDateStringFor(first.loggedAt) : null;
  const notice = historyNotice(period, firstMealDay, today);

  const fromDate = addDays(today, -(PERIODS[period].days - 1));
  const meals = await MealLog.find({
    userId: user._id,
    loggedAt: { $gte: pktDayRange(fromDate).start, $lt: pktDayRange(today).end },
  })
    .sort({ loggedAt: 1 })
    .lean();
  return { ...buildReport({ user, meals, period, today }), notice };
};

// ---------------------------------------------------------------- PDF ----

const GREEN = '#12805C';
const DARK = '#1F2937';
const MUTED = '#6B7280';
const LINE = '#E5E7EB';
const LIGHT = '#F3F7F5';

// Standard PDF fonts only cover Latin-1; anything else becomes "?" instead of
// breaking the file.
const safe = (value) => String(value ?? '').replace(/[^\x20-\x7E\xA0-\xFF]/g, '?');

const titleCase = (s) => (s ? s.charAt(0).toUpperCase() + s.slice(1) : '-');
const dash = (v, suffix = '') => (v == null || v === '' ? '-' : `${v}${suffix}`);

/// Draws the report and resolves to the PDF bytes.
const renderReportPdf = (report) =>
  new Promise((resolve, reject) => {
    const doc = new PDFDocument({ size: 'A4', margin: 40, bufferPages: true, info: { Title: 'NutriX Diet Report' } });
    const chunks = [];
    doc.on('data', (c) => chunks.push(c));
    doc.on('end', () => resolve(Buffer.concat(chunks)));
    doc.on('error', reject);

    const left = doc.page.margins.left;
    const width = doc.page.width - left - doc.page.margins.right;
    const bottom = () => doc.page.height - doc.page.margins.bottom - 20;

    const ensureSpace = (h) => {
      if (doc.y + h > bottom()) doc.addPage();
    };

    const heading = (text) => {
      ensureSpace(40);
      doc.moveDown(0.8);
      doc.font('Helvetica-Bold').fontSize(13).fillColor(GREEN).text(safe(text), left, doc.y);
      doc.moveTo(left, doc.y + 2).lineTo(left + width, doc.y + 2).strokeColor(LINE).lineWidth(1).stroke();
      doc.moveDown(0.5);
    };

    // Table with a repeated header row on every page it spans.
    const table = (columns, rows, { emptyText = 'Nothing to show.' } = {}) => {
      const rowH = 18;
      const totalW = columns.reduce((s, c) => s + c.width, 0);
      const scale = width / totalW;
      const cols = columns.map((c) => ({ ...c, w: c.width * scale }));

      const drawRow = (cells, { header = false, shade = false } = {}) => {
        ensureSpace(rowH);
        const y = doc.y;
        if (header) doc.rect(left, y, width, rowH).fill(GREEN);
        else if (shade) doc.rect(left, y, width, rowH).fill(LIGHT);
        let x = left;
        doc.font(header ? 'Helvetica-Bold' : 'Helvetica').fontSize(8.5).fillColor(header ? '#FFFFFF' : DARK);
        cols.forEach((c, i) => {
          doc.text(safe(cells[i]), x + 4, y + 5, {
            width: c.w - 8,
            height: rowH - 4,
            align: c.align || 'left',
            ellipsis: true,
            lineBreak: false,
          });
          x += c.w;
        });
        doc.x = left;
        doc.y = y + rowH;
      };

      const header = () => drawRow(cols.map((c) => c.title), { header: true });
      ensureSpace(rowH * 2);
      header();
      if (!rows.length) {
        doc.font('Helvetica-Oblique').fontSize(9).fillColor(MUTED).text(emptyText, left + 4, doc.y + 4);
        doc.moveDown(0.5);
        return;
      }
      rows.forEach((r, i) => {
        if (doc.y + rowH > bottom()) {
          doc.addPage();
          header();
        }
        drawRow(r, { shade: i % 2 === 1 });
      });
    };

    // Two-column label/value grid.
    const keyValues = (pairs) => {
      const colW = width / 2;
      const valueW = colW - 115;
      for (let i = 0; i < pairs.length; i += 2) {
        const row = [pairs[i], pairs[i + 1]].filter(Boolean);
        // A long value (e.g. an email) wraps; the row grows to fit it.
        doc.font('Helvetica-Bold').fontSize(10);
        const rowH = Math.max(18, ...row.map((pair) => doc.heightOfString(safe(pair[1]), { width: valueW }) + 6));
        ensureSpace(rowH);
        const y = doc.y;
        row.forEach((pair, j) => {
          const x = left + j * colW;
          doc.font('Helvetica').fontSize(9).fillColor(MUTED).text(safe(pair[0]), x, y, { width: 110 });
          doc.font('Helvetica-Bold').fontSize(10).fillColor(DARK).text(safe(pair[1]), x + 110, y, { width: valueW });
        });
        doc.x = left;
        doc.y = y + rowH;
      }
    };

    // ---- Header band
    doc.rect(0, 0, doc.page.width, 92).fill(GREEN);
    doc.font('Helvetica-Bold').fontSize(22).fillColor('#FFFFFF').text('NutriX Diet Report', left, 26);
    doc
      .font('Helvetica')
      .fontSize(11)
      .fillColor('#E6F4EE')
      .text(`${report.periodLabel}: ${formatDay(report.fromDate)} - ${formatDay(report.toDate)}`, left, 56);
    doc.y = 110;
    doc.x = left;

    // ---- Short history: said before anything else
    if (report.notice) {
      const text = safe(report.notice);
      doc.font('Helvetica').fontSize(10);
      const h = doc.heightOfString(text, { width: width - 24 }) + 16;
      doc.roundedRect(left, doc.y, width, h, 6).fill('#FEF3E2');
      doc.fillColor('#92400E').text(text, left + 12, doc.y + 8, { width: width - 24 });
      doc.y = doc.y + 8;
      doc.x = left;
    }

    // ---- Profile
    const p = report.profile;
    heading('Profile');
    keyValues([
      ['Name', p.name],
      ['Email', p.email],
      ['Age', dash(p.age, ' years')],
      ['Date of birth', p.dateOfBirth ? formatDay(p.dateOfBirth) : '-'],
      ['Gender', titleCase(p.gender)],
      // In the user's own units (Setup / Profile), with cm / kg alongside.
      ['Height', formatHeight(p.heightCm, p.heightUnit)],
      ['Weight', formatWeight(p.weightKg, p.weightUnit)],
      ['Target weight', formatWeight(p.targetWeightKg, p.weightUnit)],
      ['BMI', p.bmi == null ? '-' : `${p.bmi} (${p.bmiCategory})`],
      ['Activity level', ACTIVITY_LABELS[p.activityLevel] || '-'],
      ['Goal', GOAL_LABELS[p.goal] || '-'],
      [
        'Daily goals',
        report.goals
          ? `${report.goals.calorieGoal} kcal - C ${report.goals.carbsGoalG} g / P ${report.goals.proteinGoalG} g / F ${report.goals.fatsGoalG} g`
          : 'Complete setup to see goals',
      ],
    ]);

    // ---- Summary
    const s = report.summary;
    heading('Summary');
    keyValues([
      ['Meals logged', String(s.mealCount)],
      ['Days with meals', `${s.daysLogged} of ${s.totalDays}`],
      ['Avg calories / day', s.daysLogged ? `${s.averagePerLoggedDay.calories} kcal` : '-'],
      ['Avg macros / day', s.daysLogged ? `C ${s.averagePerLoggedDay.carbs} g / P ${s.averagePerLoggedDay.protein} g / F ${s.averagePerLoggedDay.fats} g` : '-'],
      ['Total calories', `${s.totals.calories} kcal`],
      ['Days over calorie goal', s.daysOverGoal == null ? '-' : `${s.daysOverGoal} of ${s.daysLogged}`],
    ]);
    doc
      .font('Helvetica-Oblique')
      .fontSize(8)
      .fillColor(MUTED)
      .text('Averages count only the days with at least one logged meal.', left, doc.y, { width });

    heading('By meal type');
    table(
      [
        { title: 'Meal', width: 3 },
        { title: 'Times logged', width: 2, align: 'right' },
        { title: 'Calories', width: 2, align: 'right' },
      ],
      report.byMealType.map((m) => [titleCase(m.mealType), m.count, `${m.calories} kcal`])
    );

    heading('Most eaten foods');
    table(
      [
        { title: 'Food', width: 5 },
        { title: 'Times', width: 1.2, align: 'right' },
        { title: 'Calories', width: 2, align: 'right' },
      ],
      report.topFoods.map((f) => [f.name, f.count, `${f.calories} kcal`]),
      { emptyText: 'No meals logged in this period.' }
    );

    if (report.monthRows) {
      heading('Month by month');
      table(
        [
          { title: 'Month', width: 2.5 },
          { title: 'Days logged', width: 2, align: 'right' },
          { title: 'Meals', width: 1.5, align: 'right' },
          { title: 'Avg kcal / day', width: 2.2, align: 'right' },
        ],
        report.monthRows.map((m) => [m.month, m.daysLogged, m.mealCount, m.avgCalories]),
        { emptyText: 'No meals logged in this period.' }
      );
    }

    heading('Day by day');
    table(
      [
        { title: 'Date', width: 2.4 },
        { title: 'Meals', width: 1.2, align: 'right' },
        { title: 'Calories', width: 1.6, align: 'right' },
        { title: 'Carbs g', width: 1.4, align: 'right' },
        { title: 'Protein g', width: 1.4, align: 'right' },
        { title: 'Fats g', width: 1.4, align: 'right' },
        { title: 'Goal', width: 1.4 },
      ],
      report.dayRows.map((d) => [
        formatDay(d.date),
        d.mealCount,
        d.calories,
        d.carbs,
        d.protein,
        d.fats,
        d.overGoal == null ? '-' : d.overGoal ? 'Over' : 'Within',
      ]),
      { emptyText: 'No meals logged in this period.' }
    );

    heading('All meals');
    table(
      [
        { title: 'Date', width: 2.1 },
        { title: 'Time', width: 1 },
        { title: 'Meal', width: 1.4 },
        { title: 'Food', width: 4 },
        { title: 'Grams', width: 1.1, align: 'right' },
        { title: 'kcal', width: 1, align: 'right' },
        { title: 'C', width: 0.9, align: 'right' },
        { title: 'P', width: 0.9, align: 'right' },
        { title: 'F', width: 0.9, align: 'right' },
      ],
      report.meals.map((m) => [
        formatDay(m.date),
        m.time,
        titleCase(m.mealType),
        m.dishName,
        m.grams,
        m.calories,
        m.carbs,
        m.protein,
        m.fats,
      ]),
      { emptyText: 'No meals logged in this period.' }
    );

    // ---- Footer on every page
    const range = doc.bufferedPageRange();
    const generated = pktDateStringFor(report.generatedAt);
    for (let i = range.start; i < range.start + range.count; i++) {
      doc.switchToPage(i);
      const y = doc.page.height - doc.page.margins.bottom - 4;
      doc.page.margins.bottom = 0; // let the footer sit below the content area
      doc
        .font('Helvetica')
        .fontSize(7.5)
        .fillColor(MUTED)
        .text(
          `Generated by NutriX on ${formatDay(generated)}. Calories and macros are estimates, not medical advice.`,
          left,
          y,
          { width: width - 60, lineBreak: false }
        )
        .text(`Page ${i - range.start + 1} of ${range.count}`, left + width - 60, y, {
          width: 60,
          align: 'right',
          lineBreak: false,
        });
    }
    doc.end();
  });

/// Download / attachment file name, e.g. "NutriX_Report_Last_7_days_2026-12-14.pdf".
const reportFileName = (report) => `NutriX_Report_${report.periodLabel.replace(/\s+/g, '_')}_${report.toDate}.pdf`;

module.exports = {
  PERIODS,
  ReportError,
  historyNotice,
  buildReport,
  prepareReport,
  renderReportPdf,
  reportFileName,
  formatDay,
};
