import 'package:flutter/widgets.dart';

import '../engine/engine.dart';

/// Disponibiliza o motor para as telas e reconstroi quando o estado muda.
class EngineScope extends InheritedNotifier<Engine> {
  const EngineScope({super.key, required Engine engine, required super.child})
      : super(notifier: engine);

  static Engine of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<EngineScope>()!.notifier!;

  static Engine read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<EngineScope>()!.notifier!;
}
