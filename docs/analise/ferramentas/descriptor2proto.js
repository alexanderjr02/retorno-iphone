// Decodifica um FileDescriptorProto serializado e imprime o .proto equivalente (proto2).
const fs = require('fs');
const buf = fs.readFileSync(process.argv[2]);
function readMsg(b) { // -> lista de {f, wt, v}
  const out = []; let p = 0;
  const varint = () => { let r = 0n, s = 0n, c; do { c = b[p++]; r |= BigInt(c & 0x7f) << s; s += 7n; } while (c & 0x80); return r; };
  while (p < b.length) {
    const key = Number(varint()), f = key >> 3, wt = key & 7;
    if (wt === 0) out.push({ f, wt, v: varint() });
    else if (wt === 2) { const n = Number(varint()); out.push({ f, wt, v: b.subarray(p, p + n) }); p += n; }
    else if (wt === 1) { out.push({ f, wt, v: b.subarray(p, p + 8) }); p += 8; }
    else if (wt === 5) { out.push({ f, wt, v: b.subarray(p, p + 4) }); p += 4; }
    else throw new Error('wire type ' + wt + ' em ' + p);
  }
  return out;
}
const S = x => x.toString('utf8'), all = (m, f) => m.filter(x => x.f === f).map(x => x.v), one = (m, f) => all(m, f)[0];
const TYPES = { 1: 'double', 2: 'float', 3: 'int64', 4: 'uint64', 5: 'int32', 6: 'fixed64', 7: 'fixed32', 8: 'bool', 9: 'string', 10: 'group', 11: 'message', 12: 'bytes', 13: 'uint32', 14: 'enum', 15: 'sfixed32', 16: 'sfixed64', 17: 'sint32', 18: 'sint64' };
const LABEL = { 1: 'optional', 2: 'required', 3: 'repeated' };
const lines = []; const ind = n => '  '.repeat(n);
function printEnum(e, d) {
  const m = readMsg(e); lines.push(`${ind(d)}enum ${S(one(m, 1))} {`);
  for (const v of all(m, 2)) { const vm = readMsg(v); lines.push(`${ind(d + 1)}${S(one(vm, 1))} = ${Number(BigInt.asIntN(32, one(vm, 2) ?? 0n))};`); }
  lines.push(`${ind(d)}}`);
}
function printMsg(mb, d) {
  const m = readMsg(mb); lines.push(`${ind(d)}message ${S(one(m, 1))} {`);
  for (const e of all(m, 4)) printEnum(e, d + 1);
  for (const n of all(m, 3)) printMsg(n, d + 1);
  for (const fb of all(m, 2)) {
    const f = readMsg(fb); const t = Number(one(f, 5)); const tn = one(f, 6);
    const opts = one(f, 8); let packed = false; if (opts) { const om = readMsg(opts); packed = one(om, 2) === 1n; }
    const def = one(f, 7); const extra = [];
    if (def) extra.push(`default = ${S(def)}`); if (packed) extra.push('packed = true');
    lines.push(`${ind(d + 1)}${LABEL[Number(one(f, 4))]} ${tn ? S(tn).replace(/^\.faderspeak\./, '') : TYPES[t]} ${S(one(f, 1))} = ${Number(one(f, 3))}${extra.length ? ' [' + extra.join(', ') + ']' : ''};`);
  }
  lines.push(`${ind(d)}}`);
}
const file = readMsg(buf);
lines.push(`// Recuperado de ${S(one(file, 1))}`, `syntax = "proto2";`, `package ${S(one(file, 2))};`);
for (const o of all(file, 8)) { const om = readMsg(o); for (const x of om) if (x.wt === 2) lines.push(`// option campo ${x.f} = "${S(x.v)}"`); }
for (const e of all(file, 5)) { lines.push(''); printEnum(e, 0); }
for (const mm of all(file, 4)) { lines.push(''); printMsg(mm, 0); }
if (all(file, 6).length) lines.push('// (servicos presentes)');
console.log(lines.join('\n'));
