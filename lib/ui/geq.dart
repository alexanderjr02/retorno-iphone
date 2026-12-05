// GEQ de 31 bandas (ActivityGEQ): bandas de -15 a +15 dB, passo 0,5 dB.
import 'package:flutter/material.dart';

import '../engine/format.dart' as fmt;
import '../proto/faderspeak.dart';
import 'controls.dart';
import 'scope.dart';
import 'theme.dart';

void openGeq(BuildContext context) {
  final e = EngineScope.read(context);
  e.syncRacks();
  e.syncGeq(0);
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GeqScreen()));
}

class GeqScreen extends StatefulWidget {
  const GeqScreen({super.key});
  @override
  State<GeqScreen> createState() => _GeqScreenState();
}

class _GeqScreenState extends State<GeqScreen> {
  int rack = 0;
  bool fine = false;

  @override
  Widget build(BuildContext context) {
    final e = EngineScope.of(context);
    final r = e.geq[rack];
    final racks = e.racks.isEmpty ? [0, 1, 2, 3] : (e.racks.keys.toList()..sort());
    final bands = r?.bandsAvail ?? 31;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 54,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  Btn(icon: Icons.close, width: 38, onTap: () => Navigator.pop(context)),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('GEQ ${rack + 1}', style: t(17, w: FontWeight.w600)),
                      Text(r == null || !r.synced ? 'carregando' : '$bands bandas disponíveis',
                          style: t(11.5, c: C.muted)),
                    ],
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: [
                        for (final k in racks) ...[
                          Btn(
                            label: 'Rack ${k + 1}',
                            on: k == rack,
                            onTap: () {
                              e.syncGeq(k);
                              setState(() => rack = k);
                            },
                          ),
                          const SizedBox(width: 6),
                        ],
                      ]),
                    ),
                  ),
                  Btn(
                    label: 'ON',
                    accent: true,
                    on: r?.on ?? false,
                    onTap: () => e.setGeq(rack, Geq.on, 0, (r?.on ?? false) ? 0 : 1),
                  ),
                  const SizedBox(width: 6),
                  Btn(
                    label: 'Link',
                    on: (r?.link ?? 0) != 0,
                    onTap: () => e.setGeq(rack, Geq.link, 0, (r?.link ?? 0) != 0 ? 0 : 1),
                  ),
                  const SizedBox(width: 6),
                  Btn(label: 'Zerar', onTap: () => e.flattenGeq(rack)),
                  const SizedBox(width: 6),
                  Btn(label: 'Fino', on: fine, onTap: () => setState(() => fine = !fine)),
                ]),
              ),
            ),
            const Divider(height: 1, color: C.line),
            Expanded(
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(8),
                itemCount: 31,
                itemBuilder: (ctx, i) {
                  final v = r?.bands[i] ?? 0;
                  return SizedBox(
                    width: 46,
                    child: Column(children: [
                      Text(fmt.geqBands[i], style: t(10.5, w: FontWeight.w600)),
                      const SizedBox(height: 6),
                      Expanded(
                        child: RotatedBox(
                          quarterTurns: 3,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: _GeqBar(
                              value: v,
                              fine: fine,
                              holdMs: e.settings.faderDelayMs,
                              onChanged: (x) => e.setGeq(rack, Geq.band, i, (x / 5).round() * 5),
                            ),
                          ),
                        ),
                      ),
                      Text((v / 10).toStringAsFixed(1), style: t(10, c: C.muted, w: FontWeight.w600)),
                    ]),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GeqBar extends StatelessWidget {
  final int value;
  final bool fine;
  final int holdMs;
  final ValueChanged<int> onChanged;
  const _GeqBar({required this.value, required this.fine, required this.holdMs, required this.onChanged});
  @override
  Widget build(BuildContext context) => HSlider(
        title: '',
        value: value,
        min: -150,
        max: 150,
        bipolar: true,
        fine: fine,
        holdMs: holdMs,
        label: (_) => '',
        onChanged: onChanged,
      );
}
