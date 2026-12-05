// Leitor de classes.dex + desmontador Dalvik minimo (somente leitura de bytes).
// Uso: node dex.js <classes.dex> <comando> [args]
//   classes <substr>            lista classes
//   class <Lpkg/Cls;|pkg.Cls>   campos e metodos
//   dis <classe> <metodo|*>     desmonta metodo(s)
//   strings <regex>             strings do dex
//   xstr <regex>                metodos que usam strings que casam
//   xref <substr>               metodos que referenciam metodo/campo que contem substr
//   descriptor <classe> <saida.bin>  remonta descriptorData do <clinit>
const fs = require('fs');
const [file, cmd, ...args] = process.argv.slice(2);
const b = fs.readFileSync(file);
const u32 = o => b.readUInt32LE(o), u16 = o => b.readUInt16LE(o);
function uleb(p) { let r = 0, s = 0, c; do { c = b[p.o++]; r |= (c & 0x7f) << s; s += 7; } while (c & 0x80); return r >>> 0; }

const H = { strN: u32(56), strO: u32(60), typN: u32(64), typO: u32(68), proN: u32(72), proO: u32(76),
  fldN: u32(80), fldO: u32(84), metN: u32(88), metO: u32(92), clsN: u32(96), clsO: u32(100) };

function mutf8(off) {
  const p = { o: off }; const n = uleb(p); let o = p.o; const cu = [];
  while (cu.length < n) {
    const a = b[o++];
    if (a < 0x80) cu.push(a);
    else if ((a & 0xe0) === 0xc0) { const c = b[o++]; cu.push(((a & 0x1f) << 6) | (c & 0x3f)); }
    else { const c = b[o++], d = b[o++]; cu.push(((a & 0x0f) << 12) | ((c & 0x3f) << 6) | (d & 0x3f)); }
  }
  return cu;
}
const strCU = []; const str = [];
for (let i = 0; i < H.strN; i++) { const cu = mutf8(u32(H.strO + i * 4)); strCU.push(cu); str.push(String.fromCharCode(...cu.slice(0, 50000))); }
const types = []; for (let i = 0; i < H.typN; i++) types.push(str[u32(H.typO + i * 4)]);
function typeList(off) { if (!off) return []; const n = u32(off); const r = []; for (let i = 0; i < n; i++) r.push(types[u16(off + 4 + i * 2)]); return r; }
const protos = []; for (let i = 0; i < H.proN; i++) { const o = H.proO + i * 12; protos.push({ ret: types[u32(o + 4)], params: typeList(u32(o + 8)) }); }
const fields = []; for (let i = 0; i < H.fldN; i++) { const o = H.fldO + i * 8; fields.push({ cls: types[u16(o)], type: types[u16(o + 2)], name: str[u32(o + 4)] }); }
const methods = []; for (let i = 0; i < H.metN; i++) { const o = H.metO + i * 8; methods.push({ cls: types[u16(o)], proto: protos[u16(o + 2)], name: str[u32(o + 4)] }); }
const fmtF = i => { const f = fields[i]; return `${f.cls}->${f.name}:${f.type}`; };
const fmtM = i => { const m = methods[i]; return `${m.cls}->${m.name}(${m.proto.params.join('')})${m.proto.ret}`; };

const classes = [];
for (let i = 0; i < H.clsN; i++) {
  const o = H.clsO + i * 32;
  const c = { name: types[u32(o)], flags: u32(o + 4), sup: u32(o + 8) === 0xffffffff ? null : types[u32(o + 8)],
    ifaces: typeList(u32(o + 12)), src: u32(o + 16) === 0xffffffff ? null : str[u32(o + 16)], fields: [], methods: [] };
  const cd = u32(o + 24);
  if (cd) {
    const p = { o: cd }; const sf = uleb(p), inf = uleb(p), dm = uleb(p), vm = uleb(p);
    for (const [n, kind] of [[sf, 'static'], [inf, 'inst']]) { let idx = 0; for (let k = 0; k < n; k++) { idx += uleb(p); const fl = uleb(p); c.fields.push({ idx, fl, kind }); } }
    for (const [n, kind] of [[dm, 'direct'], [vm, 'virtual']]) { let idx = 0; for (let k = 0; k < n; k++) { idx += uleb(p); const fl = uleb(p), code = uleb(p); c.methods.push({ idx, fl, code, kind }); } }
  }
  classes.push(c);
}
const findClass = n => { const d = n.startsWith('L') ? n : 'L' + n.replace(/\./g, '/') + ';'; return classes.find(c => c.name === d); };

// ---------- desmontador ----------
const FMT = {}, NAME = {};
const set = (lo, hi, f, names) => { for (let i = lo; i <= hi; i++) { FMT[i] = f; NAME[i] = Array.isArray(names) ? names[i - lo] : names; } };
set(0x00, 0x00, '10x', 'nop'); set(0x01, 0x01, '12x', 'move'); set(0x02, 0x02, '22x', 'move/from16'); set(0x03, 0x03, '32x', 'move/16');
set(0x04, 0x04, '12x', 'move-wide'); set(0x05, 0x05, '22x', 'move-wide/from16'); set(0x06, 0x06, '32x', 'move-wide/16');
set(0x07, 0x07, '12x', 'move-object'); set(0x08, 0x08, '22x', 'move-object/from16'); set(0x09, 0x09, '32x', 'move-object/16');
set(0x0a, 0x0d, '11x', ['move-result', 'move-result-wide', 'move-result-object', 'move-exception']);
set(0x0e, 0x0e, '10x', 'return-void'); set(0x0f, 0x11, '11x', ['return', 'return-wide', 'return-object']);
set(0x12, 0x12, '11n', 'const/4'); set(0x13, 0x13, '21s', 'const/16'); set(0x14, 0x14, '31i', 'const'); set(0x15, 0x15, '21h', 'const/high16');
set(0x16, 0x16, '21s', 'const-wide/16'); set(0x17, 0x17, '31i', 'const-wide/32'); set(0x18, 0x18, '51l', 'const-wide'); set(0x19, 0x19, '21h', 'const-wide/high16');
set(0x1a, 0x1a, '21c:s', 'const-string'); set(0x1b, 0x1b, '31c:s', 'const-string/jumbo'); set(0x1c, 0x1c, '21c:t', 'const-class');
set(0x1d, 0x1e, '11x', ['monitor-enter', 'monitor-exit']); set(0x1f, 0x1f, '21c:t', 'check-cast'); set(0x20, 0x20, '22c:t', 'instance-of');
set(0x21, 0x21, '12x', 'array-length'); set(0x22, 0x22, '21c:t', 'new-instance'); set(0x23, 0x23, '22c:t', 'new-array');
set(0x24, 0x24, '35c:t', 'filled-new-array'); set(0x25, 0x25, '3rc:t', 'filled-new-array/range'); set(0x26, 0x26, '31t', 'fill-array-data');
set(0x27, 0x27, '11x', 'throw'); set(0x28, 0x28, '10t', 'goto'); set(0x29, 0x29, '20t', 'goto/16'); set(0x2a, 0x2a, '30t', 'goto/32');
set(0x2b, 0x2c, '31t', ['packed-switch', 'sparse-switch']);
set(0x2d, 0x31, '23x', ['cmpl-float', 'cmpg-float', 'cmpl-double', 'cmpg-double', 'cmp-long']);
set(0x32, 0x37, '22t', ['if-eq', 'if-ne', 'if-lt', 'if-ge', 'if-gt', 'if-le']);
set(0x38, 0x3d, '21t', ['if-eqz', 'if-nez', 'if-ltz', 'if-gez', 'if-gtz', 'if-lez']);
set(0x3e, 0x43, '10x', 'unused');
const ARR = ['', '-wide', '-object', '-boolean', '-byte', '-char', '-short'];
set(0x44, 0x4a, '23x', ARR.map(s => 'aget' + s)); set(0x4b, 0x51, '23x', ARR.map(s => 'aput' + s));
set(0x52, 0x58, '22c:f', ARR.map(s => 'iget' + s)); set(0x59, 0x5f, '22c:f', ARR.map(s => 'iput' + s));
set(0x60, 0x66, '21c:f', ARR.map(s => 'sget' + s)); set(0x67, 0x6d, '21c:f', ARR.map(s => 'sput' + s));
const INV = ['virtual', 'super', 'direct', 'static', 'interface'];
set(0x6e, 0x72, '35c:m', INV.map(s => 'invoke-' + s)); set(0x73, 0x73, '10x', 'unused');
set(0x74, 0x78, '3rc:m', INV.map(s => 'invoke-' + s + '/range')); set(0x79, 0x7a, '10x', 'unused');
set(0x7b, 0x8f, '12x', ['neg-int', 'not-int', 'neg-long', 'not-long', 'neg-float', 'neg-double', 'int-to-long', 'int-to-float', 'int-to-double', 'long-to-int', 'long-to-float', 'long-to-double', 'float-to-int', 'float-to-long', 'float-to-double', 'double-to-int', 'double-to-long', 'double-to-float', 'int-to-byte', 'int-to-char', 'int-to-short']);
const BIN = ['add', 'sub', 'mul', 'div', 'rem', 'and', 'or', 'xor', 'shl', 'shr', 'ushr'];
const BINF = ['add', 'sub', 'mul', 'div', 'rem'];
const binNames = [...BIN.map(s => s + '-int'), ...BIN.map(s => s + '-long'), ...BINF.map(s => s + '-float'), ...BINF.map(s => s + '-double')];
set(0x90, 0xaf, '23x', binNames); set(0xb0, 0xcf, '12x', binNames.map(s => s + '/2addr'));
set(0xd0, 0xd7, '22s', ['add-int/lit16', 'rsub-int', 'mul-int/lit16', 'div-int/lit16', 'rem-int/lit16', 'and-int/lit16', 'or-int/lit16', 'xor-int/lit16']);
set(0xd8, 0xe2, '22b', ['add-int/lit8', 'rsub-int/lit8', 'mul-int/lit8', 'div-int/lit8', 'rem-int/lit8', 'and-int/lit8', 'or-int/lit8', 'xor-int/lit8', 'shl-int/lit8', 'shr-int/lit8', 'ushr-int/lit8']);
set(0xe3, 0xf9, '10x', 'unused'); set(0xfa, 0xfa, '45cc', 'invoke-polymorphic'); set(0xfb, 0xfb, '4rcc', 'invoke-polymorphic/range');
set(0xfc, 0xfc, '35c:x', 'invoke-custom'); set(0xfd, 0xfd, '3rc:x', 'invoke-custom/range'); set(0xfe, 0xfe, '21c:x', 'const-method-handle'); set(0xff, 0xff, '21c:x', 'const-method-type');
const WIDTH = { '10x': 1, '12x': 1, '11n': 1, '11x': 1, '10t': 1, '20t': 2, '22x': 2, '21t': 2, '21s': 2, '21h': 2, '21c': 2, '23x': 2, '22b': 2, '22t': 2, '22s': 2, '22c': 2, '30t': 3, '32x': 3, '31i': 3, '31t': 3, '31c': 3, '35c': 3, '3rc': 3, '45cc': 4, '4rcc': 4, '51l': 5 };
const s16 = x => (x << 16) >> 16, s8 = x => (x << 24) >> 24;
function ref(kind, idx) {
  if (kind === 's') { const s = str[idx]; return JSON.stringify(s.length > 120 ? s.slice(0, 120) + '...' : s); }
  if (kind === 't') return types[idx]; if (kind === 'f') return fmtF(idx); if (kind === 'm') return fmtM(idx); return '#' + idx;
}
function decode(u, pc) {
  const w0 = u[pc], op = w0 & 0xff, AA = w0 >> 8;
  if (op === 0 && AA) { // payloads
    if (w0 === 0x0100) { const n=u[pc+1], first=(u[pc+2]|(u[pc+3]<<16))|0; const t=[]; for(let i=0;i<n;i++) t.push(`${first+i}:+${(u[pc+4+i*2]|(u[pc+5+i*2]<<16))|0}`); return { len: n * 2 + 4, text: `packed-switch-payload n=${n} [${t.join(' ')}]` }; }
    if (w0 === 0x0200) { const n=u[pc+1]; const t=[]; for(let i=0;i<n;i++){ const k=(u[pc+2+i*2]|(u[pc+3+i*2]<<16))|0; const o=(u[pc+2+n*2+i*2]|(u[pc+3+n*2+i*2]<<16))|0; t.push(`${k}:+${o}`);} return { len: n * 4 + 2, text: `sparse-switch-payload n=${n} [${t.join(' ')}]` }; }
    if (w0 === 0x0300) { const ew = u[pc + 1], n = u[pc + 2] | (u[pc + 3] << 16); const bytes = []; for (let i = 0; i < Math.min(n * ew, 64); i++) { const cu = u[pc + 4 + (i >> 1)]; bytes.push((i & 1) ? cu >> 8 : cu & 0xff); }
      return { len: Math.floor((n * ew + 1) / 2) + 4, text: `array-data w=${ew} n=${n} [${bytes.join(',')}${n * ew > 64 ? ',...' : ''}]`, arr: { ew, n, pc } }; }
  }
  const full = FMT[op], [f, kind] = full.split(':'), name = NAME[op];
  const len = WIDTH[f]; let t, refIdx = null;
  switch (f) {
    case '10x': t = ''; break;
    case '12x': t = `v${AA & 0xf}, v${AA >> 4}`; break;
    case '11n': t = `v${AA & 0xf}, #${(AA >> 4) << 28 >> 28}`; break;
    case '11x': t = `v${AA}`; break;
    case '10t': t = `->${pc + s8(AA)}`; break;
    case '20t': t = `->${pc + s16(u[pc + 1])}`; break;
    case '22x': t = `v${AA}, v${u[pc + 1]}`; break;
    case '21t': t = `v${AA}, ->${pc + s16(u[pc + 1])}`; break;
    case '21s': t = `v${AA}, #${s16(u[pc + 1])}`; break;
    case '21h': t = `v${AA}, #${s16(u[pc + 1])}<<${op === 0x15 ? 16 : 48}`; break;
    case '21c': refIdx = u[pc + 1]; t = `v${AA}, ${ref(kind, refIdx)}`; break;
    case '23x': t = `v${AA}, v${u[pc + 1] & 0xff}, v${u[pc + 1] >> 8}`; break;
    case '22b': t = `v${AA}, v${u[pc + 1] & 0xff}, #${s8(u[pc + 1] >> 8)}`; break;
    case '22t': t = `v${AA & 0xf}, v${AA >> 4}, ->${pc + s16(u[pc + 1])}`; break;
    case '22s': t = `v${AA & 0xf}, v${AA >> 4}, #${s16(u[pc + 1])}`; break;
    case '22c': refIdx = u[pc + 1]; t = `v${AA & 0xf}, v${AA >> 4}, ${ref(kind, refIdx)}`; break;
    case '30t': t = `->${pc + ((u[pc + 1] | (u[pc + 2] << 16)) | 0)}`; break;
    case '32x': t = `v${u[pc + 1]}, v${u[pc + 2]}`; break;
    case '31i': t = `v${AA}, #${(u[pc + 1] | (u[pc + 2] << 16)) | 0}`; break;
    case '31t': t = `v${AA}, ->${pc + ((u[pc + 1] | (u[pc + 2] << 16)) | 0)}`; break;
    case '31c': refIdx = (u[pc + 1] | (u[pc + 2] << 16)) >>> 0; t = `v${AA}, ${ref(kind, refIdx)}`; break;
    case '35c': case '45cc': { const n = AA >> 4, g = AA & 0xf, w = u[pc + 2]; const regs = [w & 0xf, (w >> 4) & 0xf, (w >> 8) & 0xf, w >> 12, g].slice(0, n);
      refIdx = u[pc + 1]; t = `{${regs.map(r => 'v' + r).join(', ')}}, ${ref(kind || 'm', refIdx)}`; break; }
    case '3rc': case '4rcc': { const c = u[pc + 2]; refIdx = u[pc + 1]; t = `{v${c}..v${c + AA - 1}}, ${ref(kind || 'm', refIdx)}`; break; }
    case '51l': { let v = 0n; for (let i = 3; i >= 0; i--) v = (v << 16n) | BigInt(u[pc + 1 + i]); t = `v${AA}, #${BigInt.asIntN(64, v)}`; break; }
  }
  return { len, op, name, text: `${name} ${t}`, kind, refIdx };
}
function codeOf(m) {
  if (!m.code) return null;
  const regs = u16(m.code), ins = u16(m.code + 2), n = u32(m.code + 12);
  const u = new Array(n); for (let i = 0; i < n; i++) u[i] = u16(m.code + 16 + i * 2);
  return { regs, ins, u };
}
function* walk(u) { let pc = 0; while (pc < u.length) { const d = decode(u, pc); yield [pc, d]; pc += d.len || 1; } }
const ACC = f => [[1, 'public'], [2, 'private'], [4, 'protected'], [8, 'static'], [0x10, 'final'], [0x20, 'synchronized'], [0x100, 'native'], [0x400, 'abstract'], [0x1000, 'synthetic'], [0x10000, 'constructor']].filter(([m]) => f & m).map(([, n]) => n).join(' ');

if (cmd === 'classes') {
  for (const c of classes) if (c.name.includes(args[0] || '')) console.log(`${c.name}  extends ${c.sup}  m=${c.methods.length} f=${c.fields.length}`);
} else if (cmd === 'class') {
  const c = findClass(args[0]); if (!c) { console.log('classe nao encontrada'); process.exit(1); }
  console.log(`${c.name} extends ${c.sup} implements [${c.ifaces.join(', ')}] src=${c.src}`);
  for (const f of c.fields) console.log(`  F ${f.kind} ${ACC(f.fl)} ${fields[f.idx].name}:${fields[f.idx].type}`);
  for (const m of c.methods) { const code = codeOf(m); console.log(`  M ${ACC(m.fl)} ${methods[m.idx].name}(${methods[m.idx].proto.params.join('')})${methods[m.idx].proto.ret}  [${code ? code.u.length + ' cu' : 'sem codigo'}]`); }
} else if (cmd === 'dis') {
  const c = findClass(args[0]); if (!c) { console.log('classe nao encontrada'); process.exit(1); }
  for (const m of c.methods) {
    if (args[1] !== '*' && methods[m.idx].name !== args[1]) continue;
    const code = codeOf(m);
    console.log(`\n.method ${ACC(m.fl)} ${fmtM(m.idx)}  regs=${code ? code.regs : '-'} ins=${code ? code.ins : '-'}`);
    if (!code) continue;
    for (const [pc, d] of walk(code.u)) console.log(`  ${String(pc).padStart(5)}: ${d.text}`);
  }
} else if (cmd === 'strings') {
  const re = new RegExp(args[0], 'i'); str.forEach((s, i) => { if (re.test(s)) console.log(`${i}: ${JSON.stringify(s.slice(0, 200))}`); });
} else if (cmd === 'xstr' || cmd === 'xref') {
  const re = cmd === 'xstr' ? new RegExp(args[0], 'i') : null;
  for (const c of classes) for (const m of c.methods) {
    const code = codeOf(m); if (!code) continue; const hits = new Set();
    for (const [, d] of walk(code.u)) {
      if (d.refIdx == null) continue;
      if (cmd === 'xstr' && d.kind === 's' && re.test(str[d.refIdx])) hits.add(JSON.stringify(str[d.refIdx].slice(0, 100)));
      if (cmd === 'xref' && (d.kind === 'm' || d.kind === 'f')) { const r = d.kind === 'm' ? fmtM(d.refIdx) : fmtF(d.refIdx); if (r.includes(args[0])) hits.add(r); }
    }
    if (hits.size) console.log(`${fmtM(m.idx)}\n    ${[...hits].join('\n    ')}`);
  }
} else if (cmd === 'descriptor') {
  const c = findClass(args[0]); const m = c.methods.find(x => methods[x.idx].name === '<clinit>');
  const code = codeOf(m); const parts = [];
  for (const [, d] of walk(code.u)) {
    if (d.kind === 's') parts.push(d.refIdx);
    if (d.kind === 'm' && /internalBuildGeneratedFileFrom/.test(methods[d.refIdx].name)) break;
  }
  const bytes = []; let bad = 0;
  for (const i of parts) for (const cu of strCU[i]) { if (cu > 255) bad++; bytes.push(cu & 0xff); }
  fs.writeFileSync(args[1], Buffer.from(bytes));
  console.log(`${parts.length} pedacos de string, ${bytes.length} bytes, ${bad} caracteres fora de 0-255`);
}

// ---------- simulador de inicializador estatico: extrai arrays atribuidos a campos ----------
if (cmd === 'arrays') {
  const c = findClass(args[0]); const m = c.methods.find(x => methods[x.idx].name === (args[1] || '<clinit>'));
  const code = codeOf(m); const u = code.u; const R = {}; const out = {};
  for (const [pc, d] of walk(u)) {
    const w0 = u[pc], op = w0 & 0xff, AA = w0 >> 8;
    if (d.text.startsWith('array-data') || d.text.includes('payload')) continue;
    switch (op) {
      case 0x12: R[AA & 0xf] = (AA >> 4) << 28 >> 28; break;
      case 0x13: R[AA] = s16(u[pc + 1]); break;
      case 0x14: R[AA] = (u[pc + 1] | (u[pc + 2] << 16)) | 0; break;
      case 0x15: { const b = Buffer.alloc(4); b.writeInt32LE(s16(u[pc + 1]) << 16); R[AA] = { f: b.readFloatLE(0), i: s16(u[pc + 1]) << 16 }; break; }
      case 0x1a: R[AA] = str[u[pc + 1]]; break;
      case 0x1b: R[AA] = str[(u[pc + 1] | (u[pc + 2] << 16)) >>> 0]; break;
      case 0x23: { const n = R[AA >> 4]; R[AA & 0xf] = { arr: new Array(typeof n === 'number' ? n : 0).fill(null), t: types[u[pc + 1]] }; break; }
      case 0x26: { const tgt = pc + ((u[pc + 1] | (u[pc + 2] << 16)) | 0); const ew = u[tgt + 1], n = u[tgt + 2] | (u[tgt + 3] << 16);
        const bytes = Buffer.alloc(n * ew); for (let i = 0; i < n * ew; i++) { const cu = u[tgt + 4 + (i >> 1)]; bytes[i] = (i & 1) ? cu >> 8 : cu & 0xff; }
        const a = R[AA]; const isF = a && /\[F/.test(a.t);
        a.arr = []; for (let i = 0; i < n; i++) a.arr.push(ew === 4 ? (isF ? bytes.readFloatLE(i * 4) : bytes.readInt32LE(i * 4)) : ew === 2 ? bytes.readInt16LE(i * 2) : ew === 8 ? bytes.readDoubleLE(i * 8) : bytes.readInt8(i));
        break; }
      case 0x4d: case 0x4b: { const w1 = u[pc + 1]; const arr = R[w1 & 0xff], idx = R[w1 >> 8]; if (arr && arr.arr) arr.arr[idx] = R[AA]; break; }
      case 0x69: case 0x67: { const f = fields[u[pc + 1]]; const v = R[AA]; out[f.name] = v && v.arr ? v.arr : v; break; }
      case 0x01: case 0x07: R[AA & 0xf] = R[AA >> 4]; break;
      case 0x08: case 0x02: R[AA] = R[u[pc + 1]]; break;
    }
  }
  fs.writeFileSync(args[2], JSON.stringify(out));
  for (const [k, v] of Object.entries(out)) console.log(k, Array.isArray(v) ? `len=${v.length} primeiros=${JSON.stringify(v.slice(0, 6))} ultimos=${JSON.stringify(v.slice(-3))}` : JSON.stringify(v));
}
