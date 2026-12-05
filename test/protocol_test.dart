import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:retorno/net/md5.dart';
import 'package:retorno/proto/faderspeak.dart';
import 'package:retorno/proto/pb.dart';

void main() {
  test('MD5 igual ao RFC 1321', () {
    expect(md5Hex(''), 'd41d8cd98f00b204e9800998ecf8427e');
    expect(md5Hex('a'), '0cc175b9c0f1b6a831c399e269772661');
    expect(md5Hex('abc'), '900150983cd24fb0d6963f7d28e17f72');
    expect(md5Hex('message digest'), 'f96b697d7cb7938d525a2f31aaf161d0');
    expect(md5Hex('12345678901234567890123456789012345678901234567890123456789012345678901234567890'),
        '57edf4a22be3c955ac49da2e2107b67a');
    expect(md5Hex('1234'), '81dc9bdb52d04dc20036dbd8313ed055');
  });

  test('varint: negativo ocupa 10 bytes como no Java e volta igual', () {
    final w = PbWriter()..int32(1, -63);
    final b = w.toBytes();
    expect(b.length, 11); // tag + 10
    expect(b.sublist(1), [0xC1, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x01]);
    expect(PbMsg.parse(b).int32(1), -63);
    for (final v in [0, 1, 127, 128, 300, 1023, 65535, 2147483647, -1, -260, -540, -960, -2147483648]) {
      final m = PbMsg.parse((PbWriter()..int32(5, v)).toBytes());
      expect(m.int32(5), v, reason: 'valor $v');
    }
  });

  test('repetido aceita formato packed', () {
    // campo 5, wire 2, 3 bytes: 1, 2, 3
    final m = PbMsg.parse(Uint8List.fromList([0x2A, 3, 1, 2, 3]));
    expect(m.int32s(5), [1, 2, 3]);
  });

  test('moldura de 4 bytes big-endian, chegando em pedacos', () {
    final a = frame(Uint8List.fromList(List.generate(300, (i) => i % 256)));
    expect(a.sublist(0, 4), [0, 0, 1, 44]);
    final b = frame(Uint8List.fromList([9, 9]));
    final all = [...a, ...b];
    final r = FrameReader();
    final got = <Uint8List>[];
    for (int i = 0; i < all.length; i += 7) {
      got.addAll(r.add(all.sublist(i, i + 7 > all.length ? all.length : i + 7)));
    }
    expect(got.length, 2);
    expect(got[0].length, 300);
    expect(got[1], [9, 9]);
  });

  test('login tem os campos que o app Android manda', () {
    final bytes = baseMsg(
      sessionId: 0,
      userName: 'bateria',
      passHash: md5Hex('1234'),
      version: kProtocolVersion,
      command: commandMsg(Cmd.getSys),
    );
    final m = PbMsg.parse(bytes);
    expect(m.string(F.userName), 'bateria');
    expect(m.string(F.passHash), '81dc9bdb52d04dc20036dbd8313ed055');
    expect(m.string(F.version), '20151123.0');
    expect(m.uint(F.sessionId), 0);
    final c = m.message(F.command)!;
    expect(c.int32(1), Cmd.getSys);
    expect(c.int32(2), P.none);
  });

  test('mapa de campos do ChannelSync', () {
    expect(channelSyncField(3), (P.ha, null));
    expect(channelSyncField(6), (P.fader, null));
    expect(channelSyncField(17), (P.panLink, null));
    expect(channelSyncField(18), (P.muteGroup, 0));
    expect(channelSyncField(25), (P.muteGroup, 7));
    expect(channelSyncField(34), (P.insertOn, null));
    expect(channelSyncField(59), (P.eq4G, null));
    expect(channelSyncField(60), (P.dyn0On, null));
    expect(channelSyncField(79), (P.dyn1Threshold, null));
    expect(channelSyncField(81), (P.sendToMix, -1));
    expect(channelSyncField(88), (P.sendToMatrixPan, -1));
    for (final p in [P.ha, P.fader, P.pan, P.eqAtt, P.eq4G, P.dyn0On, P.dyn1Threshold]) {
      final f = channelSyncFieldOf(p)!;
      expect(channelSyncField(f)!.$1, p);
    }
  });
}
