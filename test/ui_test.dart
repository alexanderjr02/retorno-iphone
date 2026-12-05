// Monta as telas no tamanho de iPhones deitados e falha se algo estourar.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retorno/engine/engine.dart';
import 'package:retorno/engine/model.dart';
import 'package:retorno/engine/settings.dart';
import 'package:retorno/main.dart';
import 'package:retorno/net/transport.dart';
import 'package:retorno/ui/channel.dart';
import 'package:retorno/ui/scope.dart';
import 'package:retorno/ui/theme.dart';

Future<Engine> demo(WidgetTester tester, String user, String pass) async {
  final e = Engine(store: MemoryStore(), transportFactory: (_) => SimTransport());
  e.settings
    ..host = 'demo'
    ..user = user
    ..password = pass;
  await tester.runAsync(() async {
    await e.connect();
    for (int i = 0; i < 100 && !(e.online && (e.mainSynced || e.needPickMix)); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  });
  return e;
}

void main() {
  for (final size in const [Size(844, 390), Size(667, 375), Size(932, 430)]) {
    testWidgets('telas cabem em ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final e = await demo(tester, 'admin', '');
      expect(e.online, isTrue);
      await tester.pumpWidget(RetornoApp(engine: e));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Bumbo'), findsOneWidget);

      // tela de canal, todas as abas
      final ctx = tester.element(find.text('Bumbo'));
      openChannel(ctx, 0);
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      for (final tab in ['DYN', 'EQ', 'ENVIOS', 'MAIN']) {
        await tester.tap(find.text(tab));
        await tester.pump(const Duration(milliseconds: 100));
      }
      Navigator.of(tester.element(find.text('MAIN'))).pop();
      await tester.pumpAndSettle(const Duration(milliseconds: 50));

      await tester.runAsync(() => e.disconnect());
      await tester.pump(const Duration(seconds: 4));
    });
  }

  testWidgets('usuario do retorno ve a escolha de mix', (tester) async {
    tester.view.physicalSize = const Size(844, 390) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final e = await demo(tester, 'bateria', '1234');
    await tester.pumpWidget(EngineScope(
      engine: e,
      child: MaterialApp(theme: buildTheme(), home: const Scaffold(body: SizedBox())),
    ));
    await tester.pumpWidget(RetornoApp(engine: e));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Qual mix você quer controlar?'), findsOneWidget);
    await tester.ensureVisible(find.text('Bateria'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Bateria'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() async {
      for (int i = 0; i < 50 && !e.mixSynced[0]; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pump(const Duration(milliseconds: 300));
    expect(e.activeMix, 0);
    expect(e.mode, FaderMode.sof);
    expect(e.mixSynced[0], isTrue);
    expect(find.text('Qual mix você quer controlar?'), findsNothing);
    await tester.runAsync(() => e.disconnect());
    await tester.pump(const Duration(seconds: 4));
  });
}
