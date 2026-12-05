// Gera lib/engine/tables.dart a partir de docs/analise/FaderControl.json
// Uso: node gen_tables.js docs/analise/FaderControl.json lib/engine/tables.dart
const fs = require('fs');
const [, , src, dst] = process.argv;
const d = JSON.parse(fs.readFileSync(src, 'utf8'));
let o = '// Gerado de docs/analise/FaderControl.json (tabelas extraidas do APK 3.1.1).\n' +
  '// Nao editar a mao.\n// ignore_for_file: constant_identifier_names\n\n';
const num = (a) => '[' + a.map((x) => {
  let s = Number(x).toString();
  if (!/[.e]/.test(s)) s += '.0';
  return s;
}).join(',') + ']';
const esc = (x) => String(x).split('\\').join('\\\\').split("'").join("\\'").split('$').join('\\$');
const str = (a) => '[' + a.map((x) => "'" + esc(x) + "'").join(',') + ']';
for (const k of Object.keys(d)) {
  const a = d[k];
  o += (typeof a[0] === 'number'
    ? 'const List<double> ' + k + ' = ' + num(a)
    : 'const List<String> ' + k + ' = ' + str(a)) + ';\n\n';
}
fs.writeFileSync(dst, o);
