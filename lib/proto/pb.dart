// Codificador e leitor minimo de Protocol Buffers (proto2), sem dependencias.
//
// Usa so aritmetica (nada de deslocamento acima de 32 bits) para funcionar
// igual no iPhone e na previa web, onde inteiros sao double do JavaScript.
import 'dart:convert';
import 'dart:typed_data';

const int _two32 = 4294967296;

/// Monta uma mensagem campo a campo.
class PbWriter {
  final BytesBuilder _b = BytesBuilder(copy: false);

  void _byte(int v) => _b.addByte(v);

  /// Varint sem sinal (ate 32 bits) ou int32 negativo (10 bytes, como o Java faz).
  void varint(int v) {
    if (v < 0) {
      // Complemento de dois em 64 bits: os 32 de cima sao todos 1.
      int low = v + _two32; // 0..2^32-1
      for (int i = 0; i < 4; i++) {
        _byte((low % 128) | 0x80);
        low = low ~/ 128;
      }
      // bits 28..31 do valor + bits 32..34 (todos 1)
      _byte((low % 16) | 0x70 | 0x80);
      for (int i = 0; i < 4; i++) {
        _byte(0xFF);
      }
      _byte(0x01);
      return;
    }
    int x = v;
    while (x >= 128) {
      _byte((x % 128) | 0x80);
      x = x ~/ 128;
    }
    _byte(x);
  }

  void _tag(int field, int wire) => varint(field * 8 + wire);

  void int32(int field, int v) {
    _tag(field, 0);
    varint(v);
  }

  void boolean(int field, bool v) => int32(field, v ? 1 : 0);

  void bytes(int field, List<int> data) {
    _tag(field, 2);
    varint(data.length);
    _b.add(data);
  }

  void string(int field, String s) => bytes(field, utf8.encode(s));

  void message(int field, PbWriter w) => bytes(field, w.toBytes());

  Uint8List toBytes() => _b.toBytes();
}

/// Mensagem lida: cada campo guarda a lista de valores na ordem em que chegaram.
/// Varint vira int (32 bits de baixo, sem sinal); tamanho-delimitado vira Uint8List.
class PbMsg {
  final Map<int, List<Object>> fields;
  PbMsg(this.fields);

  static PbMsg parse(Uint8List data) {
    final r = _Reader(data);
    final map = <int, List<Object>>{};
    while (!r.done) {
      final key = r.varint32();
      final field = key ~/ 8;
      final wire = key % 8;
      Object value;
      switch (wire) {
        case 0:
          value = r.varint32();
          break;
        case 1:
          value = r.take(8);
          break;
        case 2:
          final len = r.varint32();
          value = r.take(len);
          break;
        case 5:
          value = r.take(4);
          break;
        default:
          throw FormatException('wire type $wire não suportado');
      }
      (map[field] ??= <Object>[]).add(value);
    }
    return PbMsg(map);
  }

  bool has(int f) => fields.containsKey(f);

  /// Valor unsigned de 32 bits (ultimo valor vence, como no protobuf).
  int? uint(int f) {
    final l = fields[f];
    if (l == null) return null;
    final v = l.last;
    return v is int ? v : null;
  }

  int? int32(int f) {
    final u = uint(f);
    if (u == null) return null;
    return u >= 0x80000000 ? u - _two32 : u;
  }

  bool? boolean(int f) {
    final u = uint(f);
    return u == null ? null : u != 0;
  }

  String? string(int f) {
    final l = fields[f];
    if (l == null) return null;
    final v = l.last;
    return v is Uint8List ? utf8.decode(v, allowMalformed: true) : null;
  }

  PbMsg? message(int f) {
    final l = fields[f];
    if (l == null) return null;
    final v = l.last;
    return v is Uint8List ? PbMsg.parse(v) : null;
  }

  List<PbMsg> messages(int f) =>
      (fields[f] ?? const []).whereType<Uint8List>().map(PbMsg.parse).toList();

  /// Repetido de int32: aceita formato normal e "packed".
  List<int> int32s(int f) {
    final out = <int>[];
    for (final v in fields[f] ?? const <Object>[]) {
      if (v is int) {
        out.add(v >= 0x80000000 ? v - _two32 : v);
      } else if (v is Uint8List) {
        final r = _Reader(v);
        while (!r.done) {
          final u = r.varint32();
          out.add(u >= 0x80000000 ? u - _two32 : u);
        }
      }
    }
    return out;
  }

  List<bool> bools(int f) => int32s(f).map((v) => v != 0).toList();

  List<String> strings(int f) => (fields[f] ?? const [])
      .whereType<Uint8List>()
      .map((b) => utf8.decode(b, allowMalformed: true))
      .toList();
}

class _Reader {
  final Uint8List d;
  int p = 0;
  _Reader(this.d);
  bool get done => p >= d.length;

  /// Le um varint inteiro e devolve so os 32 bits de baixo, sem sinal.
  int varint32() {
    int result = 0;
    int mul = 1;
    int i = 0;
    while (true) {
      if (p >= d.length) throw const FormatException('varint truncado');
      final b = d[p++];
      if (i < 5) {
        result += (b % 128) * mul;
        mul *= 128;
      }
      i++;
      if (b < 128) break;
      if (i > 10) throw const FormatException('varint longo demais');
    }
    return result % _two32;
  }

  Uint8List take(int n) {
    if (p + n > d.length) throw const FormatException('campo truncado');
    final out = Uint8List.sublistView(d, p, p + n);
    p += n;
    return out;
  }
}
