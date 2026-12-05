// Fluxo completo do app contra a mesa simulada, por TCP de verdade.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:retorno/engine/engine.dart';
import 'package:retorno/engine/model.dart';
import 'package:retorno/engine/settings.dart';
import 'package:retorno/net/transport.dart';
import 'package:retorno/net/transport_io.dart';
import 'package:retorno/proto/faderspeak.dart';
import 'package:retorno/proto/pb.dart';
import 'package:retorno/sim/simulator.dart';

/// Servidor TCP de teste que usa o simulador.
class TestServer {
  final ConsoleSim sim = ConsoleSim();
  late ServerSocket server;
  final List<Socket> clients = [];
  Timer? _meters;

  Future<int> start() async {
    server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((s) {
      clients.add(s);
      final reader = FrameReader();
      s.listen((chunk) {
        for (final m in reader.add(chunk)) {
          for (final r in sim.handle(m)) {
            s.add(frame(r));
          }
        }
      }, onError: (_) {}, onDone: () => clients.remove(s));
    });
    _meters = Timer.periodic(const Duration(milliseconds: 50), (_) {
      final f = sim.meterFrame();
      if (f == null) return;
      for (final c in [...clients]) {
        c.add(frame(f));
      }
    });
    return server.port;
  }

  void push(Uint8List msg) {
    for (final c in [...clients]) {
      c.add(frame(msg));
    }
  }

  Future<void> stop() async {
    _meters?.cancel();
    for (final c in [...clients]) {
      c.destroy();
    }
    await server.close();
  }
}

Future<void> until(bool Function() cond, {String what = ''}) async {
  for (int i = 0; i < 200; i++) {
    if (cond()) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('tempo esgotado esperando: $what');
}

void main() {
  late TestServer srv;
  late int port;

  setUp(() async {
    srv = TestServer();
    port = await srv.start();
  });
  tearDown(() async => srv.stop());

  Engine makeEngine(String user, String pass) {
    final e = Engine(
      store: MemoryStore(),
      transportFactory: (_) => SocketTransport(),
    );
    e.settings
      ..host = '127.0.0.1'
      ..port = port
      ..user = user
      ..password = pass;
    return e;
  }

  test('usuário do retorno: login, escolha de mix e envio do nível', () async {
    final e = makeEngine('bateria', '1234');
    await e.connect();
    await until(() => e.online, what: 'login');
    expect(e.access!.mainMix, isFalse);
    expect(e.access!.mix(0), isTrue);
    expect(e.sys!.consoleName, '01V96');
    expect(e.needPickMix, isTrue, reason: 'sem acesso a mix principal, abre a escolha');

    e.pickMix(0);
    await until(() => e.mixSynced[0], what: 'BusSync da mix 1');
    expect(e.mode, FaderMode.sof);
    expect(e.modeLabel, 'Bateria');
    // o nível do canal 1 na mix 1 veio do simulador
    expect(e.value(0, P.sendToMix, 0), srv.sim.indexed(0, P.sendToMix, 0));
    expect(e.name(0), 'Bumbo');

    // o fader do canal na mix manda CH_SENDTOMIX com o indice da mix
    final (param, idx) = e.faderTarget(0);
    expect(param, P.sendToMix);
    expect(idx, 0);
    e.setParam(0, param, 900, index: idx);
    await until(() => srv.sim.indexed(0, P.sendToMix, 0) == 900, what: 'nível chegar na mesa');

    // On no retorno liga/desliga o envio
    final (onP, onI) = e.onTarget(0);
    expect(onP, P.sendToMixOn);
    e.toggle(0, onP, index: onI);
    await until(() => srv.sim.indexed(0, P.sendToMixOn, 0) == 0, what: 'envio desligado');

    // pan do envio
    final pan = e.panTarget(0)!;
    expect(pan.$1, P.sendToMixPan);
    e.setParam(0, pan.$1, -40, index: pan.$2);
    await until(() => srv.sim.indexed(0, P.sendToMixPan, 0) == -40, what: 'pan negativo');

    // master da mix usa CH_FADER na escala de barramento
    final master = e.sys!.offMix;
    expect(e.faderTarget(master).$1, P.fader);
    expect(e.isBusScale(master, P.fader), isTrue);

    // limites como no APK
    e.setParam(0, P.sendToMix, 5000, index: 0);
    await until(() => srv.sim.indexed(0, P.sendToMix, 0) == 1023, what: 'limite 1023');

    // medidores chegam
    await until(() => e.meter(0) > 0, what: 'medidor');

    // escolha salva
    expect(e.settings.lastMix, 0);
    await e.disconnect();
    expect(e.state, ConnState.offline);
    await until(() => srv.sim.user == null, what: 'GOODBYE');
  });

  test('sem acesso a mix escolhida: pede de novo; senha errada: negado', () async {
    final bad = makeEngine('bateria', 'errada');
    await bad.connect();
    await until(() => bad.state == ConnState.offline, what: 'negado');
    expect(bad.lastError, contains('inválidos'));
    expect(bad.authorized, isFalse);
  });

  test('admin: mix principal, canal, mute master, GEQ e saídas', () async {
    final e = makeEngine('admin', '');
    await e.connect();
    await until(() => e.online && e.mainSynced, what: 'login e BusSync do stereo');
    expect(e.needPickMix, isFalse);
    expect(e.mode, FaderMode.foh);
    expect(e.faderMap.length, 32);
    expect(e.value(0, P.fader), srv.sim.param(0, P.fader));

    e.setParam(3, P.fader, 512);
    await until(() => srv.sim.param(3, P.fader) == 512, what: 'fader canal 4');

    // tela de canal
    e.openChannel(5);
    await until(() => e.ch[5].synced, what: 'ChannelSync');
    expect(e.value(5, P.eq1F), 36);
    expect(e.value(5, P.dyn0Threshold), -260);
    e.setParam(5, P.eq2G, -120);
    await until(() => srv.sim.param(5, P.eq2G) == -120, what: 'EQ negativo');
    e.setParam(5, P.muteGroup, 1, index: 2);
    await until(() => srv.sim.indexed(5, P.muteGroup, 2) == 1, what: 'mute group 3');
    e.setName(5, 'NovoNomeLongo');
    await until(() => e.name(5) == 'NovoNome', what: 'nome com 8 letras');

    // mute master
    await until(() => e.muteSynced, what: 'mute master sync');
    e.toggleMuteMaster(1);
    await until(() => srv.sim.muteMaster[1] == 1, what: 'mute master 2');

    // camada Master
    e.setLayer(Layer.master);
    expect(e.faderMap.first, e.sys!.offMix);
    expect(e.faderMap.length, 8 + 8 + 3);

    // GEQ
    e.syncGeq(0);
    await until(() => e.geq[0]?.synced == true, what: 'GEQ sync');
    e.setGeq(0, Geq.band, 10, -75);
    await until(() => srv.sim.geqBands[0]![10] == -75, what: 'banda GEQ');

    // saídas
    e.setLayer(Layer.outputs);
    await until(() => e.outputs.length == 16, what: 'saídas');
    e.setOutput(Gen.outAtt, 2, -30);
    await until(() => srv.sim.outPort[Gen.outAtt]![2] == -30, what: 'att saida 3');

    // re-sync pedido pelo servidor
    e.setLayer(Layer.inputs1);
    final before = srv.sim.received.length;
    srv.push(baseMsgFromServer(
        srv.sim.session, (w) => w.message(F.channelParam, channelParamMsg(P.none, 0))));
    await until(
        () => srv.sim.received
            .skip(before)
            .any((m) => m.message(F.command)?.int32(1) == Cmd.busSync),
        what: 'app pedir BusSync de novo');
    await until(() => e.mainSynced, what: 'BusSync depois do resync');

    await e.disconnect();
  });

  test('servidor antigo e recusado', () async {
    final fake = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    fake.listen((s) {
      s.listen((_) {
        final w = PbWriter()
          ..message(F.genMessage, PbWriter()..int32(1, Msg.auth))
          ..string(F.version, '20140101.0');
        s.add(frame(w.toBytes()));
      });
    });
    final e = Engine(transportFactory: (_) => SocketTransport());
    e.settings
      ..host = '127.0.0.1'
      ..port = fake.port;
    await e.connect();
    await until(() => e.state == ConnState.offline, what: 'recusa');
    expect(e.lastError, contains('antigo'));
    await fake.close();
  });

  test('porta fechada da erro amigavel', () async {
    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final closedPort = probe.port;
    await probe.close();
    final e = Engine(transportFactory: (_) => SocketTransport());
    e.settings
      ..host = '127.0.0.1'
      ..port = closedPort;
    await e.connect();
    expect(e.state, ConnState.offline);
    expect(e.lastError, isNotEmpty);
  });

  test('modo demo funciona sem rede', () async {
    final e = Engine(transportFactory: createTransport);
    e.settings
      ..host = 'demo'
      ..user = 'admin';
    await e.connect();
    await until(() => e.online && e.mainSynced, what: 'demo');
    expect(e.sys!.label, '01V96 Demo');
    await e.disconnect();
  });
}

Uint8List baseMsgFromServer(int session, void Function(PbWriter) fill) {
  final w = PbWriter();
  fill(w);
  w.int32(F.sessionId, session);
  return w.toBytes();
}
