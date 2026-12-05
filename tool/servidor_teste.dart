// Servidor de teste para rodar no PC de casa: imita o servidor da mesa.
//
//   cd retorno-iphone
//   dart run tool/servidor_teste.dart          (porta 12301)
//
// No iPhone, em Configuracoes, ponha o IP deste PC, porta 12301,
// usuario "bateria" e senha "1234" (ou "admin" sem senha).
// Nao rode na rede da igreja enquanto o servidor de verdade estiver ligado.
import 'dart:async';
import 'dart:io';

import 'package:retorno/proto/faderspeak.dart';
import 'package:retorno/sim/simulator.dart';

Future<void> main(List<String> args) async {
  final port = args.isNotEmpty ? int.parse(args.first) : kDefaultPort;
  final server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
  final ips = <String>[];
  for (final nic in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
    ips.addAll(nic.addresses.map((a) => a.address));
  }
  stdout.writeln('Servidor de teste na porta $port. IPs deste PC: ${ips.join(', ')}');
  stdout.writeln('Usuarios: bateria / 1234 (so a Mix 1), admin / (sem senha). Ctrl+C para parar.');
  await for (final s in server) {
    final sim = ConsoleSim();
    final reader = FrameReader();
    final who = '${s.remoteAddress.address}:${s.remotePort}';
    stdout.writeln('conectou $who');
    final meters = Timer.periodic(const Duration(milliseconds: 100), (_) {
      final f = sim.meterFrame();
      if (f != null) s.add(frame(f));
    });
    s.listen((chunk) {
      for (final m in reader.add(chunk)) {
        for (final r in sim.handle(m)) {
          s.add(frame(r));
        }
      }
    }, onDone: () {
      meters.cancel();
      stdout.writeln('saiu $who');
    }, onError: (_) => meters.cancel());
  }
}
