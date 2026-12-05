// MD5 proprio (RFC 1321). O app Android manda a senha assim: MD5 dos bytes
// UTF-8, em hexadecimal minusculo, sem sal. Escrito aqui para não depender de
// pacote externo; conferido com os vetores do RFC nos testes.
import 'dart:convert';

const List<int> _s = [
  7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
  5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
  4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
  6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
];

const List<int> _k = [
  0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee, 0xf57c0faf, 0x4787c62a,
  0xa8304613, 0xfd469501, 0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be,
  0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821, 0xf61e2562, 0xc040b340,
  0x265e5a51, 0xe9b6c7aa, 0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
  0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed, 0xa9e3e905, 0xfcefa3f8,
  0x676f02d9, 0x8d2a4c8a, 0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c,
  0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70, 0x289b7ec6, 0xeaa127fa,
  0xd4ef3085, 0x04881d05, 0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
  0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039, 0x655b59c3, 0x8f0ccc92,
  0xffeff47d, 0x85845dd1, 0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1,
  0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391,
];

const int _m = 0xFFFFFFFF;

int _rotl(int x, int c) => ((x << c) | (x >> (32 - c))) & _m;

String md5Hex(String text) {
  final msg = List<int>.from(utf8.encode(text));
  final bitLen = msg.length * 8;
  msg.add(0x80);
  while (msg.length % 64 != 56) {
    msg.add(0);
  }
  var len = bitLen;
  for (int i = 0; i < 8; i++) {
    msg.add(len % 256);
    len = len ~/ 256;
  }

  int a0 = 0x67452301, b0 = 0xefcdab89, c0 = 0x98badcfe, d0 = 0x10325476;
  final w = List<int>.filled(16, 0);
  for (int chunk = 0; chunk < msg.length; chunk += 64) {
    for (int i = 0; i < 16; i++) {
      final j = chunk + i * 4;
      w[i] = msg[j] | (msg[j + 1] << 8) | (msg[j + 2] << 16) | ((msg[j + 3] << 24) & _m);
      w[i] &= _m;
    }
    int a = a0, b = b0, c = c0, d = d0;
    for (int i = 0; i < 64; i++) {
      int f, g;
      if (i < 16) {
        f = (b & c) | ((~b & _m) & d);
        g = i;
      } else if (i < 32) {
        f = (d & b) | ((~d & _m) & c);
        g = (5 * i + 1) % 16;
      } else if (i < 48) {
        f = b ^ c ^ d;
        g = (3 * i + 5) % 16;
      } else {
        f = c ^ (b | (~d & _m));
        g = (7 * i) % 16;
      }
      f = (f + a + _k[i] + w[g]) & _m;
      a = d;
      d = c;
      c = b;
      b = (b + _rotl(f, _s[i])) & _m;
    }
    a0 = (a0 + a) & _m;
    b0 = (b0 + b) & _m;
    c0 = (c0 + c) & _m;
    d0 = (d0 + d) & _m;
  }
  final sb = StringBuffer();
  for (final v in [a0, b0, c0, d0]) {
    for (int i = 0; i < 4; i++) {
      sb.write(((v >> (8 * i)) & 0xFF).toRadixString(16).padLeft(2, '0'));
    }
  }
  return sb.toString();
}
