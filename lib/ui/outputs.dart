// Camada de saídas: atenuação (-96 a +24 dB), delay (0 a 600 ms) e fase.
import 'package:flutter/material.dart';

import '../engine/format.dart' as fmt;
import '../engine/model.dart';
import '../proto/faderspeak.dart';
import 'controls.dart';
import 'scope.dart';
import 'theme.dart';

class OutputsView extends StatelessWidget {
  final bool fine;
  const OutputsView({super.key, required this.fine});

  @override
  Widget build(BuildContext context) {
    final e = EngineScope.of(context);
    final s = e.settings;
    final delay = e.mode == FaderMode.outportDelay;
    if (e.outputs.isEmpty) {
      return const Center(child: StatusLine(Icons.hourglass_empty, 'Carregando saídas da mesa'));
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(children: [
            Btn(label: 'Atenuação', on: !delay, onTap: () => e.setOutputMode(false)),
            const SizedBox(width: 6),
            Btn(label: 'Delay', on: delay, onTap: () => e.setOutputMode(true)),
          ]),
        ),
        Expanded(
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(8),
            itemCount: e.outputs.length,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (ctx, i) {
              final o = e.outputs[i];
              return SizedBox(
                width: 92,
                child: Column(children: [
                  Container(
                    height: 34,
                    alignment: Alignment.center,
                    decoration:
                        BoxDecoration(border: Border.all(color: C.line), borderRadius: BorderRadius.circular(7)),
                    child: Text(o.name, maxLines: 1, style: t(11.5, w: FontWeight.w600)),
                  ),
                  const SizedBox(height: 10),
                  if (!delay)
                    Knob(
                      title: 'ATT',
                      value: o.att,
                      min: -960,
                      max: 240,
                      size: 52,
                      twirl: s.twirl,
                      fine: fine,
                      holdMs: s.faderDelayMs,
                      label: (v) => fmt.div10(v),
                      onChanged: (v) => e.setOutput(Gen.outAtt, i, v),
                    )
                  else
                    Knob(
                      title: 'DELAY',
                      value: o.delayTime,
                      min: 0,
                      max: 60000,
                      size: 52,
                      twirl: s.twirl,
                      fine: fine,
                      holdMs: s.faderDelayMs,
                      label: fmt.outputDelay,
                      onChanged: (v) => e.setOutput(Gen.outDelayTime, i, v),
                    ),
                  const Spacer(),
                  Btn(
                    label: 'DELAY ON',
                    on: o.delayOn != 0,
                    height: 30,
                    fontSize: 11,
                    width: double.infinity,
                    onTap: () => e.setOutput(Gen.outDelayOn, i, o.delayOn != 0 ? 0 : 1),
                  ),
                  const SizedBox(height: 6),
                  Btn(
                    label: 'FASE',
                    on: o.phase != 0,
                    height: 30,
                    fontSize: 11,
                    width: double.infinity,
                    onTap: () => e.setOutput(Gen.outPhase, i, o.phase != 0 ? 0 : 1),
                  ),
                ]),
              );
            },
          ),
        ),
      ],
    );
  }
}
