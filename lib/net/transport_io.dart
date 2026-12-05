import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'transport.dart';

Transport createSocketTransport() => SocketTransport();

/// TCP como no app Android: 5 s para conectar, sem atraso de Nagle.
class SocketTransport implements Transport {
  Socket? _s;
  final _ctrl = StreamController<List<int>>();

  @override
  Future<void> connect(String host, int port) async {
    final h = host.trim();
    if (h.isEmpty) throw TransportError('Servidor não configurado.');
    try {
      final s = await Socket.connect(h, port, timeout: const Duration(seconds: 5));
      s.setOption(SocketOption.tcpNoDelay, true);
      _s = s;
      s.listen(_ctrl.add,
          onError: (Object _) => _finish(), onDone: _finish, cancelOnError: true);
    } on SocketException catch (e) {
      throw TransportError(_explain(e));
    } on TimeoutException {
      throw TransportError('Não achei o servidor. Confira o IP e o Wi-Fi.');
    }
  }

  String _explain(SocketException e) {
    final msg = '${e.message} ${e.osError?.message ?? ''}'.toLowerCase();
    final code = e.osError?.errorCode;
    if (msg.contains('lookup') || msg.contains('nodename') || msg.contains('host')) {
      return 'Não reconheci o endereco. Confira o que foi digitado e o Wi-Fi.';
    }
    if (code == 61 || code == 111 || msg.contains('refused')) {
      return 'O servidor recusou a conexão. Confira a porta e se o programa está aberto no PC.';
    }
    if (msg.contains('timed out') || code == 60 || code == 110) {
      return 'Não achei o servidor. Confira o IP e o Wi-Fi.';
    }
    if (msg.contains('local network') || code == 65 || msg.contains('no route')) {
      return 'Sem acesso a rede local. Libere "Rede local" para o app nos Ajustes do iPhone.';
    }
    return 'Não consegui conectar: ${e.message}';
  }

  void _finish() {
    if (!_ctrl.isClosed) _ctrl.close();
  }

  @override
  void send(Uint8List framed) {
    try {
      _s?.add(framed);
    } catch (_) {
      _finish();
    }
  }

  @override
  Stream<List<int>> get incoming => _ctrl.stream;

  @override
  Future<void> close() async {
    try {
      await _s?.flush();
    } catch (_) {}
    _s?.destroy();
    _finish();
  }
}
