// Minimal .xlsx reader for the import script: the first sheet's cell values.
// Replaces exceljs, whose zip dependencies (unzipper, archiver, uuid) carry
// security advisories with no fixed exceljs release. Reads only — never writes.
//
// Handles what our food sheet uses: shared strings (incl. rich text), inline
// strings, formula results (cached <v>), numbers and booleans. Empty cells and
// empty strings come back as null (same as the old exceljs-based reader).
const fs = require('fs');
const { unzipSync, strFromU8 } = require('fflate');

const decode = (s) =>
  s.replace(/&(amp|lt|gt|quot|apos|#x[0-9a-fA-F]+|#\d+);/g, (_, e) => {
    switch (e) {
      case 'amp': return '&';
      case 'lt': return '<';
      case 'gt': return '>';
      case 'quot': return '"';
      case 'apos': return "'";
      default:
        return String.fromCodePoint(e[1] === 'x' ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10));
    }
  });

const attr = (tag, name) => {
  const m = tag.match(new RegExp(`\\s${name}="([^"]*)"`));
  return m ? decode(m[1]) : null;
};

// All <t> text of a string item, skipping phonetic runs (<rPh>).
const textOf = (xml) => {
  const withoutPhonetic = xml.replace(/<rPh\b[\s\S]*?<\/rPh>/g, '');
  let out = '';
  for (const m of withoutPhonetic.matchAll(/<t(?:\s[^>]*)?>([\s\S]*?)<\/t>|<t(?:\s[^>]*)?\/>/g)) out += decode(m[1] ?? '');
  return out;
};

// "AB12" -> column 28 (1-based).
const columnIndex = (ref) => {
  let n = 0;
  for (const ch of ref.replace(/\d+$/, '')) n = n * 26 + (ch.charCodeAt(0) - 64);
  return n;
};

const read = (files, name) => {
  const file = files[name];
  return file ? strFromU8(file) : null;
};

/// Returns { sheetCount, rows } where rows is a Map of 1-based row number ->
/// Map of 1-based column -> value (string | number | boolean | null).
const readFirstSheet = (xlsxPath) => {
  const files = unzipSync(new Uint8Array(fs.readFileSync(xlsxPath)));

  const workbook = read(files, 'xl/workbook.xml');
  if (!workbook) throw new Error('Not an .xlsx file (xl/workbook.xml missing)');
  const sheets = [...workbook.matchAll(/<sheet\b[^>]*\/?>/g)].map((m) => m[0]);
  if (!sheets.length) throw new Error('The workbook has no sheets');

  // First sheet -> its XML file, via the workbook relationships.
  const relId = attr(sheets[0], 'r:id');
  const rels = read(files, 'xl/_rels/workbook.xml.rels') || '';
  const rel = [...rels.matchAll(/<Relationship\b[^>]*\/?>/g)].map((m) => m[0]).find((r) => attr(r, 'Id') === relId);
  let target = rel ? attr(rel, 'Target') : 'worksheets/sheet1.xml';
  target = target.startsWith('/') ? target.slice(1) : `xl/${target}`;
  const sheetXml = read(files, target);
  if (!sheetXml) throw new Error(`Sheet file ${target} missing`);

  const shared = [...(read(files, 'xl/sharedStrings.xml') || '').matchAll(/<si>([\s\S]*?)<\/si>|<si\/>/g)].map((m) =>
    textOf(m[1] ?? '')
  );

  const rows = new Map();
  for (const rowMatch of sheetXml.matchAll(/<row\b([^>]*)>([\s\S]*?)<\/row>/g)) {
    const rowNumber = Number(attr(`<row${rowMatch[1]}>`, 'r'));
    const cells = new Map();
    for (const c of rowMatch[2].matchAll(/<c\b([^>]*?)(?:\/>|>([\s\S]*?)<\/c>)/g)) {
      const open = `<c${c[1]}>`;
      const body = c[2] ?? '';
      const type = attr(open, 't');
      const v = body.match(/<v>([\s\S]*?)<\/v>/);
      let value = null;
      if (type === 'inlineStr') {
        value = textOf((body.match(/<is>([\s\S]*?)<\/is>/) || [])[1] || '');
      } else if (v) {
        const raw = decode(v[1]);
        if (type === 's') value = shared[Number(raw)];
        else if (type === 'str' || type === 'e') value = raw;
        else if (type === 'b') value = raw === '1';
        else value = Number(raw);
      }
      if (value === '') value = null;
      cells.set(columnIndex(attr(open, 'r')), value);
    }
    rows.set(rowNumber, cells);
  }
  return { sheetCount: sheets.length, rows };
};

module.exports = { readFirstSheet };
