import 'transport.dart';

/// Na previa web não existe socket TCP: so o modo demonstração funciona.
Transport createSocketTransport() => _WebOnly();

class _WebOnly implements Transport {
  @override
  Future<void> connect(String host, int port) async {
    throw TransportError(
        'No navegador só funciona o modo demonstração. Use "demo" como servidor.');
  }

  @override
  void send(_) {}

  @override
  Stream<List<int>> get incoming => const Stream.empty();

  @override
  Future<void> close() async {}
}
