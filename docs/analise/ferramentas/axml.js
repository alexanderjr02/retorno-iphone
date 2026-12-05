// Leitor de XML binario do Android (AXML) + tabela de recursos (resources.arsc).
// Uso: node axml.js <pasta-do-apk-descompactado> <arquivo-axml relativo> [...mais arquivos]
//      node axml.js <pasta> --strings   (lista strings do app)
const fs = require('fs'), path = require('path');

function readStringPool(b, off) {
  const headerSize = b.readUInt16LE(off + 2), size = b.readUInt32LE(off + 4);
  const count = b.readUInt32LE(off + 8), flags = b.readUInt32LE(off + 16);
  const stringsStart = b.readUInt32LE(off + 20), utf8 = (flags & 0x100) !== 0;
  const out = [];
  for (let i = 0; i < count; i++) {
    let p = off + stringsStart + b.readUInt32LE(off + headerSize + i * 4);
    if (utf8) {
      let n = b[p++]; if (n & 0x80) p++;
      let len = b[p++]; if (len & 0x80) len = ((len & 0x7f) << 8) | b[p++];
      out.push(b.toString('utf8', p, p + len));
    } else {
      let len = b.readUInt16LE(p); p += 2;
      if (len & 0x8000) { len = ((len & 0x7fff) << 16) | b.readUInt16LE(p); p += 2; }
      out.push(b.toString('utf16le', p, p + len * 2));
    }
  }
  return { strings: out, size };
}

function complexToFloat(data) {
  const radixMult = [1 / (1 << 0), 1 / (1 << 7), 1 / (1 << 15), 1 / (1 << 23)];
  const mantissa = data >> 8, radix = (data >> 4) & 3;
  return mantissa * radixMult[radix];
}
const DIM = ['px', 'dp', 'sp', 'pt', 'in', 'mm'];

function parseArsc(file) {
  const b = fs.readFileSync(file);
  const res = new Map();
  let p = b.readUInt16LE(2); // pula header da tabela
  let global = null;
  while (p < b.length) {
    const type = b.readUInt16LE(p), hsz = b.readUInt16LE(p + 2), size = b.readUInt32LE(p + 4);
    if (type === 0x0001 && !global) global = readStringPool(b, p).strings;
    else if (type === 0x0200) {
      const pkgId = b.readUInt32LE(p + 8);
      const typeStrings = readStringPool(b, p + b.readUInt32LE(p + 268)).strings;
      const keyStrings = readStringPool(b, p + b.readUInt32LE(p + 276)).strings;
      let q = p + hsz;
      while (q < p + size) {
        const t = b.readUInt16LE(q), th = b.readUInt16LE(q + 2), ts = b.readUInt32LE(q + 4);
        if (t === 0x0201) {
          const typeId = b[q + 8], count = b.readUInt32LE(q + 12), start = b.readUInt32LE(q + 16);
          const lang = b.toString('latin1', q + 20 + 8, q + 20 + 10).replace(/\0/g, '');
          for (let e = 0; e < count; e++) {
            const eo = b.readUInt32LE(q + th + e * 4);
            if (eo === 0xffffffff) continue;
            const ep = q + start + eo, flags = b.readUInt16LE(ep + 2), key = b.readUInt32LE(ep + 4);
            const id = ((pkgId & 0xff) << 24) | (typeId << 16) | e;
            const name = typeStrings[typeId - 1] + '/' + keyStrings[key];
            let value = null;
            if (!(flags & 1)) {
              const dt = b[ep + 8 + 3], data = b.readUInt32LE(ep + 8 + 4);
              value = fmtValue(dt, data, global, null);
            }
            const prev = res.get(id >>> 0);
            if (!prev || (lang === '' && prev.lang !== '')) res.set(id >>> 0, { name, value, lang });
          }
        }
        q += ts;
      }
    }
    p += size;
  }
  return res;
}

function fmtValue(dt, data, pool, resMap) {
  switch (dt) {
    case 0x00: return null;
    case 0x01: { const r = resMap && resMap.get(data >>> 0); return r ? '@' + r.name : '@0x' + (data >>> 0).toString(16); }
    case 0x02: return '?0x' + (data >>> 0).toString(16);
    case 0x03: return pool ? pool[data] : '#str' + data;
    case 0x04: { const f = Buffer.alloc(4); f.writeUInt32LE(data >>> 0); return String(f.readFloatLE(0)); }
    case 0x05: return complexToFloat(data) + (DIM[data & 0xf] || '?');
    case 0x06: return (complexToFloat(data) * 100) + '%';
    case 0x10: return String(data | 0);
    case 0x11: return '0x' + (data >>> 0).toString(16);
    case 0x12: return data ? 'true' : 'false';
    default: if (dt >= 0x1c && dt <= 0x1f) return '#' + (data >>> 0).toString(16).padStart(8, '0');
      return `(t${dt.toString(16)}:${data >>> 0})`;
  }
}

function parseAxml(file, resMap) {
  const b = fs.readFileSync(file);
  let p = 8, pool = [], depth = 0, out = [];
  while (p < b.length) {
    const type = b.readUInt16LE(p), hsz = b.readUInt16LE(p + 2), size = b.readUInt32LE(p + 4);
    if (type === 0x0001) pool = readStringPool(b, p).strings;
    else if (type === 0x0102) {
      const name = pool[b.readUInt32LE(p + 20)], ac = b.readUInt16LE(p + 28), as = b.readUInt16LE(p + 26);
      const attrs = [];
      for (let i = 0; i < ac; i++) {
        const a = p + 16 + 20 + i * as - 20 + 20; // inicio dos atributos = p + 16 + attributeStart
        const ap = p + 16 + b.readUInt16LE(p + 24) + i * as;
        const an = pool[b.readUInt32LE(ap + 4)], raw = b.readUInt32LE(ap + 8);
        const dt = b[ap + 15], data = b.readUInt32LE(ap + 16);
        let v = raw !== 0xffffffff ? pool[raw] : fmtValue(dt, data, pool, resMap);
        if (dt === 0x01 && resMap) {
          const r = resMap.get(data >>> 0);
          if (r && r.value != null && /^string\//.test(r.name)) v += ` ("${r.value}")`;
        }
        attrs.push(`${an}="${v}"`);
      }
      out.push('  '.repeat(depth) + `<${name}${attrs.length ? ' ' + attrs.join(' ') : ''}>`);
      depth++;
    } else if (type === 0x0103) depth--;
    p += size;
  }
  return out.join('\n');
}

const [dir, ...files] = process.argv.slice(2);
const resMap = parseArsc(path.join(dir, 'resources.arsc'));
if (files[0] === '--strings') {
  for (const [id, r] of resMap) if (r.name.startsWith('string/')) console.log(`0x${id.toString(16)}  ${r.name} = ${JSON.stringify(r.value)}`);
} else if (files[0] === '--ids') {
  for (const [id, r] of resMap) if (!r.name.startsWith('string/')) console.log(`0x${id.toString(16)}  ${r.name}${r.value != null ? ' = ' + r.value : ''}`);
} else for (const f of files) { console.log(`\n######## ${f} ########`); console.log(parseAxml(path.join(dir, f), resMap)); }
