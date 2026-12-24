// Loads final_consolidated_dataset.xlsx (one sheet, one row per food, values
// per 100 g) into the ManualFood collection that Manual Log searches.
//
// Offline tool, not part of the server (nothing in app.js requires it).
//
//   node scripts/import_manual_foods.js [path/to/final_consolidated_dataset.xlsx]
//        [--backup-dir <folder>]
//
// - Values are copied exactly: no rounding, no trimming, no "fixes". Rows
//   with no source stay; match_type "Proxy" rows stay as they are.
// - Safe to run twice: each row is upserted by dish_name (unique in the
//   sheet), so a second run updates in place and adds no duplicates.
// - Never deletes: foods already in the collection that old meal logs point
//   to (MealLog.foodId) keep existing even if the sheet changes.
// - Before writing, the current collection (if any) is dumped to a JSON
//   backup in --backup-dir (default: a NutriX_backups folder next to the
//   repo, outside git).
const fs = require('fs');
const path = require('path');
const { readFirstSheet } = require('./xlsxReader');
const mongoose = require('mongoose');
const ManualFood = require('../models/ManualFood');

const REPO_ROOT = path.resolve(__dirname, '..', '..');
const DEFAULT_XLSX = path.join(REPO_ROOT, 'final_consolidated_dataset.xlsx');
const DEFAULT_BACKUP_DIR = path.join(REPO_ROOT, '..', 'NutriX_backups');

const EXPECTED_ROWS = 2488;

// spreadsheet column -> ManualFood field
const COLUMNS = {
  dish_name: 'dishName',
  calories: 'calories',
  carbs: 'carbs',
  protein: 'protein',
  fats: 'fats',
  standard_urdu_name: 'urduName',
  matched_dataset: 'matchedDataset',
  matched_excel_row: 'matchedExcelRow',
  nutrix_key: 'nutrixKey',
  match_type: 'matchType',
  reference_item: 'referenceItem',
  notes: 'notes',
};
const NUMBER_FIELDS = ['calories', 'carbs', 'protein', 'fats', 'matchedExcelRow'];
const REQUIRED_FIELDS = ['dishName', 'urduName', 'calories', 'carbs', 'protein', 'fats'];

// Reads every food row of the sheet. Throws on a missing column or a row
// whose required values are missing / not numbers — nothing is written then.
const readFoods = async (xlsxPath) => {
  const { sheetCount, rows } = readFirstSheet(xlsxPath);
  if (sheetCount !== 1) {
    throw new Error(`Expected one sheet, found ${sheetCount}`);
  }

  const header = {};
  for (const [col, value] of rows.get(1) || []) {
    if (value !== null) header[col] = value;
  }
  const missing = Object.keys(COLUMNS).filter((name) => !Object.values(header).includes(name));
  if (missing.length) throw new Error(`Missing columns: ${missing.join(', ')}`);

  const foods = [];
  const rowNumbers = [...rows.keys()].filter((n) => n !== 1).sort((a, b) => a - b);
  for (const rowNumber of rowNumbers) {
    const row = rows.get(rowNumber);
    const food = {};
    for (const [col, name] of Object.entries(header)) {
      const field = COLUMNS[name];
      if (field) food[field] = row.get(Number(col)) ?? null;
    }
    if (Object.values(food).every((v) => v === null)) continue; // trailing empty row
    for (const field of REQUIRED_FIELDS) {
      if (food[field] === null) throw new Error(`Row ${rowNumber}: ${field} is empty`);
    }
    for (const field of NUMBER_FIELDS) {
      if (food[field] !== null && typeof food[field] !== 'number') {
        throw new Error(`Row ${rowNumber}: ${field} is not a number (${food[field]})`);
      }
    }
    for (const field of ['dishName', 'urduName']) food[field] = String(food[field]);
    foods.push(food);
  }
  return foods;
};

const backupExisting = async (backupDir) => {
  const existing = await ManualFood.find().lean();
  if (existing.length === 0) return null;
  fs.mkdirSync(backupDir, { recursive: true });
  const stamp = new Date().toISOString().replace(/[:.]/g, '-');
  const file = path.join(backupDir, `manual_foods_backup_${stamp}.json`);
  fs.writeFileSync(file, JSON.stringify(existing, null, 2));
  return file;
};

// Upserts every row by dishName. Returns the counts.
const importManualFoods = async (xlsxPath = DEFAULT_XLSX, { backupDir = DEFAULT_BACKUP_DIR } = {}) => {
  const foods = await readFoods(xlsxPath);
  const names = new Set(foods.map((f) => f.dishName));
  if (names.size !== foods.length) throw new Error('dish_name is not unique in the sheet');

  const backupFile = backupDir ? await backupExisting(backupDir) : null;
  const result = await ManualFood.bulkWrite(
    foods.map((food) => ({
      updateOne: { filter: { dishName: food.dishName }, update: { $set: food }, upsert: true },
    })),
    { ordered: true }
  );
  return {
    rowsRead: foods.length,
    inserted: result.upsertedCount,
    matched: result.matchedCount,
    updated: result.modifiedCount,
    total: await ManualFood.countDocuments(),
    backupFile,
  };
};

const main = async () => {
  require('dotenv').config({ path: path.join(__dirname, '..', '.env') });
  const args = process.argv.slice(2);
  const backupIdx = args.indexOf('--backup-dir');
  const backupDir = backupIdx >= 0 ? args.splice(backupIdx, 2)[1] : DEFAULT_BACKUP_DIR;
  const xlsxPath = args[0] || DEFAULT_XLSX;

  await mongoose.connect(process.env.MONGO_URI);
  try {
    const counts = await importManualFoods(xlsxPath, { backupDir });
    console.log(`Read ${counts.rowsRead} rows from ${xlsxPath}`);
    console.log(`Inserted ${counts.inserted}, already there ${counts.matched} (changed ${counts.updated})`);
    console.log(`ManualFood documents now: ${counts.total}`);
    if (counts.backupFile) console.log(`Previous list backed up to ${counts.backupFile}`);
    if (counts.rowsRead !== EXPECTED_ROWS) {
      console.warn(`WARNING: expected ${EXPECTED_ROWS} rows, read ${counts.rowsRead}`);
    }
    // The roti CSV's breads and values (the xlsx import just reset them).
    const { importRotiFoods } = require('./import_roti_foods');
    const xlsxNames = new Set((await readFoods(xlsxPath)).map((f) => f.dishName));
    console.log('Roti CSV:', await importRotiFoods({ xlsxNames }));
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

module.exports = { importManualFoods, readFoods, EXPECTED_ROWS, DEFAULT_XLSX };
