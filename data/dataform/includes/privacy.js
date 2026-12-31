// Removes e-mail addresses and long numbers (phone, card, account) before text reaches a model or a person.
// This catches common patterns, not everything: that is why the text never leaves the staging dataset.
function redact(column) {
  return `REGEXP_REPLACE(REGEXP_REPLACE(${column}, r"[\\w.+-]+@[\\w-]+\\.[\\w.-]+", "[email]"), r"\\+?\\d[\\d ()-]{7,}\\d", "[number]")`;
}

module.exports = { redact };
