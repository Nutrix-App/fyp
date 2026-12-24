// roti-nutrition-small-medium-large.csv (repo root, user-collected) in the
// ManualFood collection, per 100 g:
// - adds the breads that final_consolidated_dataset.xlsx doesn't have (bajra,
//   jowar, tandoori and rumali roti, lachha paratha): breadPieces.json addedFoods;
// - gives 8 breads that are in the xlsx (makki, missi, bhatura, sheermal,
//   taftan, kulcha, roghni naan) the CSV's values instead: csvValueFoods
//   (user decision 2026-12-25). import_manual_foods.js runs this after every
//   xlsx import, so a re-import doesn't bring the xlsx values back.
//
// Offline tool, not part of the server:
//   node scripts/import_roti_foods.js
//
// - Values are copied from the CSV exactly; the CSV itself is checked
//   against data/breadPieces.json first (nothing is written if they differ).
// - Safe to run twice: upserts by dishName.
// - An added bread must not be in the xlsx (it refuses instead); a
//   csvValueFoods bread must be in the collection already (only its values
//   change). The old values are kept in notes.
const fs = require('fs');
const path = require('path');
const mongoose = require('mongoose');
const ManualFood = require('../models/ManualFood');
const { addedFoods, csvValueFoods, csvFile } = require('../data/breadPieces.json');

const REPO_ROOT = path.resolve(__dirname, '..', '..');
const DEFAULT_CSV = path.join(REPO_ROOT, csvFile);

/// The CSV's rows: [{ food, size, weight_g, kcal_per_100g, ... }].
const readRotiCsv = (csvPath = DEFAULT_CSV) => {
  const lines = fs.readFileSync(csvPath, 'utf8').trim().split(/\r?\n/);
  const header = lines[0].split(',');
  return lines.slice(1).map((line) => Object.fromEntries(line.split(',').map((v, i) => [header[i], v])));
};

/// Per-100 g values of [list] (addedFoods or csvValueFoods), read from the
/// CSV and checked against breadPieces.json.
const csvValues = (list, csvPath) => {
  const rows = readRotiCsv(csvPath);
  return list.map((f) => {
    const row = rows.find((r) => r.food === f.csvFood && r.size === 'medium');
    if (!row) throw new Error(`${f.csvFood} is not in ${csvFile}`);
    const values = {
      calories: Number(row.kcal_per_100g),
      carbs: Number(row.carbs_per_100g),
      protein: Number(row.protein_per_100g),
      fats: Number(row.fat_per_100g),
    };
    for (const [k, v] of Object.entries(values)) {
      if (v !== f[k]) throw new Error(`${f.dishName}: ${k} is ${v} in the CSV but ${f[k]} in breadPieces.json`);
    }
    return { food: f, values };
  });
};

/// ManualFood documents for the added breads, values from the CSV.
const rotiFoodDocs = (csvPath = DEFAULT_CSV) =>
  csvValues(addedFoods, csvPath).map(({ food: f, values }) => ({
      dishName: f.dishName,
      urduName: f.urduName,
      ...values,
      matchedDataset: csvFile,
      matchType: 'Exact',
      referenceItem: f.csvFood,
      notes: `Added from ${csvFile} (per 100 g); not in final_consolidated_dataset.xlsx.`,
  }));

/// Upserts the added breads. [xlsxNames]: dish names in the xlsx, to refuse
/// overwriting one of them.
const importRotiFoods = async ({ csvPath = DEFAULT_CSV, xlsxNames = null } = {}) => {
  const docs = rotiFoodDocs(csvPath);
  if (xlsxNames) {
    const clash = docs.filter((d) => xlsxNames.has(d.dishName));
    if (clash.length) throw new Error(`Already in the xlsx: ${clash.map((d) => d.dishName).join(', ')}`);
  }
  const result = await ManualFood.bulkWrite(
    docs.map((doc) => ({ updateOne: { filter: { dishName: doc.dishName }, update: { $set: doc }, upsert: true } }))
  );

  // Breads in the xlsx that take the CSV's values.
  let changed = 0;
  for (const { food: f, values } of csvValues(csvValueFoods, csvPath)) {
    const doc = await ManualFood.findOne({ dishName: f.dishName });
    if (!doc) throw new Error(`${f.dishName} is not in the food list`);
    const same = Object.entries(values).every(([k, v]) => doc[k] === v);
    if (same && doc.matchedDataset === csvFile) continue;
    const old = `xlsx values were ${doc.calories} kcal, ${doc.carbs} C, ${doc.protein} P, ${doc.fats} F per 100 g`;
    Object.assign(doc, values, {
      matchedDataset: csvFile,
      referenceItem: f.csvFood,
      notes: `Per-100 g values from ${csvFile} (user decision 2026-12-25); ${old}.`,
    });
    await doc.save();
    changed += 1;
  }
  return { added: result.upsertedCount, updated: result.modifiedCount, total: docs.length, csvValues: changed };
};

const main = async () => {
  require('dotenv').config({ path: path.join(__dirname, '..', '.env') });
  const { readFoods, DEFAULT_XLSX } = require('./import_manual_foods');
  const xlsxNames = new Set((await readFoods(DEFAULT_XLSX)).map((f) => f.dishName));
  await mongoose.connect(process.env.MONGO_URI);
  try {
    // Backup of what this changes, next to the repo (outside git).
    const names = [...addedFoods, ...csvValueFoods].map((f) => f.dishName);
    const before = await ManualFood.find({ dishName: { $in: names } }).lean();
    const dir = path.join(REPO_ROOT, '..', 'NutriX_backups');
    fs.mkdirSync(dir, { recursive: true });
    const file = path.join(dir, `roti_foods_backup_${new Date().toISOString().replace(/[:.]/g, '-')}.json`);
    fs.writeFileSync(file, JSON.stringify(before, null, 2));
    console.log(`backup: ${file}`);
    console.log(await importRotiFoods({ xlsxNames }));
  } finally {
    await mongoose.disconnect();
  }
};

if (require.main === module) {
  main().catch((err) => {
    console.error(err.message);
    process.exit(1);
  });
}

module.exports = { importRotiFoods, rotiFoodDocs, readRotiCsv, DEFAULT_CSV };
