import 'dart:async';
import 'dart:typed_data';

import '../proto/faderspeak.dart';
import '../sim/simulator.dart';
import 'transport_stub.dart' if (dart.library.io) 'transport_io.dart' as platform;

/// Erro de conexão ja com a mensagem para mostrar na tela.
class TransportError implements Exception {
  final String message;
  TransportError(this.message);
  @override
  String toString() => message;
}

/// Caminho de bytes ate o servidor. [incoming] fecha quando a conexão cai.
abstract class Transport {
  Future<void> connect(String host, int port);
  void send(Uint8List framed);
  Stream<List<int>> get incoming;
  Future<void> close();
}

bool isDemoHost(String host) => host.trim().toLowerCase() == 'demo';

Transport createTransport(String host) {
  if (isDemoHost(host)) return SimTransport();
  return platform.createSocketTransport();
}

/// Liga o app ao simulador dentro do proprio aparelho.
class SimTransport implements Transport {
  final ConsoleSim sim;
  final _ctrl = StreamController<List<int>>();
  final _reader = FrameReader();
  Timer? _meters;
  bool _open = false;

  SimTransport({ConsoleSim? sim}) : sim = sim ?? ConsoleSim();

  @override
  Future<void> connect(String host, int port) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    _open = true;
    _meters = Timer.periodic(const Duration(milliseconds: 100), (_) {
      final f = sim.meterFrame();
      if (f != null && _open) _ctrl.add(frame(f));
    });
  }

  @override
  void send(Uint8List framed) {
    if (!_open) return;
    for (final msg in _reader.add(framed)) {
      for (final r in sim.handle(msg)) {
        scheduleMicrotask(() {
          if (_open) _ctrl.add(frame(r));
        });
      }
    }
  }

  @override
  Stream<List<int>> get incoming => _ctrl.stream;

  @override
  Future<void> close() async {
    _open = false;
    _meters?.cancel();
    if (!_ctrl.isClosed) await _ctrl.close();
  }
}
