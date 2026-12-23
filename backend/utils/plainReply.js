// NutriBot's chat bubble shows plain text: markdown marks would show as
// characters (**Snack**), and dashes or quoted words read like a script. This
// is the last step before any reply is saved and sent, so a reply from Gemini
// that slips (or an older template) still reads like a person wrote it.

const plainReply = (text) =>
  String(text ?? '')
    // **bold**, __bold__ -> bold
    .replace(/\*\*([^*]+)\*\*/g, '$1')
    .replace(/__([^_]+)__/g, '$1')
    .replace(/\*\*/g, '')
    // headings: "## Today" -> "Today"
    .replace(/^#{1,6}\s+/gm, '')
    // "- item" / "* item" lists -> "• item"
    .replace(/^\s*[-*]\s+/gm, '• ')
    // em / en dashes between words -> a comma
    .replace(/\s*[—–]\s*/g, ', ')
    // "word" / “word” / 'word' around a short phrase -> word
    .replace(/["“”]([^"“”\n]{1,40})["“”]/g, '$1')
    .replace(/(^|[\s(])'([^'\n]{1,30})'(?=[\s).,!?:;]|$)/g, '$1$2')
    // tidy what the swaps leave
    .replace(/ ,/g, ',')
    .replace(/,{2,}/g, ',')
    .replace(/[ \t]{2,}/g, ' ')
    .trim();

module.exports = { plainReply };
