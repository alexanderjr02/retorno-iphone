// Extrai strings ASCII e UTF-16LE de um arquivo e filtra por regex. Uso: node strings.js <arquivo> <regex> [min]
const fs = require('fs');
const [file, pattern, minArg] = process.argv.slice(2);
const min = parseInt(minArg || '6', 10);
const re = new RegExp(pattern, 'i');
const buf = fs.readFileSync(file);
const out = new Set();
let cur = '';
for (let i = 0; i < buf.length; i++) {
  const c = buf[i];
  if (c >= 0x20 && c < 0x7f) cur += String.fromCharCode(c);
  else { if (cur.length >= min) out.add(cur); cur = ''; }
}
if (cur.length >= min) out.add(cur);
cur = '';
for (let i = 0; i + 1 < buf.length; i += 2) {
  const c = buf[i], h = buf[i + 1];
  if (h === 0 && c >= 0x20 && c < 0x7f) cur += String.fromCharCode(c);
  else { if (cur.length >= min) out.add(cur); cur = ''; }
}
cur = '';
for (let i = 1; i + 1 < buf.length; i += 2) {
  const c = buf[i], h = buf[i + 1];
  if (h === 0 && c >= 0x20 && c < 0x7f) cur += String.fromCharCode(c);
  else { if (cur.length >= min) out.add(cur); cur = ''; }
}
for (const s of out) if (re.test(s)) console.log(s.slice(0, 300));
