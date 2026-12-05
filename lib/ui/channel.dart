// Tela de canal: MAIN, DYN, EQ e ENVIOS (ActivityChannelMain/EQ e abas).
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../engine/engine.dart';
import '../engine/format.dart' as fmt;
import '../engine/model.dart';
import '../proto/faderspeak.dart';
import 'controls.dart';
import 'scope.dart';
import 'theme.dart';

void openChannel(BuildContext context, int n) {
  final e = EngineScope.read(context);
  e.openChannel(n);
  Navigator.of(context).push(PageRouteBuilder(
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (_, _, _) => ChannelScreen(start: n),
    transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
  ));
}

enum _Tab { main, dyn, eq, sends }

class ChannelScreen extends StatefulWidget {
  final int start;
  const ChannelScreen({super.key, required this.start});
  @override
  State<ChannelScreen> createState() => _ChannelScreenState();
}

class _ChannelScreenState extends State<ChannelScreen> {
  late int n = widget.start;
  _Tab tab = _Tab.main;
  bool fine = false;
  static int? _eqClipboard;

  List<int> _order(Engine e) {
    final s = e.sys!;
    return [
      for (int i = 0; i < s.maxInputs; i++) s.offInput + i,
      for (int i = 0; i < s.maxStin; i++) s.offStin + i,
      for (int i = 0; i < s.maxMix; i++) s.offMix + i,
      for (int i = 0; i < s.maxMatrix; i++) s.offMatrix + i,
      for (int i = 0; i < 3; i++) s.offStereo + i,
    ].where(e.canAccessChannel).toList();
  }

  void _go(Engine e, int dir) {
    final list = _order(e);
    final i = list.indexOf(n);
    if (i < 0 || list.isEmpty) return;
    final next = list[(i + dir + list.length) % list.length];
    e.openChannel(next);
    setState(() => n = next);
  }

  @override
  Widget build(BuildContext context) {
    final e = EngineScope.of(context);
    if (e.sys == null || n >= e.ch.length) {
      return const Scaffold(body: SizedBox());
    }
    final c = e.ch[n];
    final isInput = c.type == ChType.input || c.type == ChType.stin;
    final tabs = [
      _Tab.main,
      if (isInput) _Tab.dyn,
      _Tab.eq,
      if (isInput) _Tab.sends,
    ];
    if (!tabs.contains(tab)) tab = _Tab.main;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 54,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Btn(icon: Icons.close, width: 38, onTap: () => Navigator.pop(context)),
                    const SizedBox(width: 6),
                    Btn(icon: Icons.chevron_left, width: 38, onTap: () => _go(e, -1)),
                    const SizedBox(width: 4),
                    Btn(icon: Icons.chevron_right, width: 38, onTap: () => _go(e, 1)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _rename(context, e),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(children: [
                              Flexible(
                                child: Text(e.name(n),
                                    maxLines: 1, overflow: TextOverflow.ellipsis, style: t(17, w: FontWeight.w600)),
                              ),
                              const SizedBox(width: 6),
                              const Icon(Icons.edit_outlined, size: 14, color: C.dim),
                            ]),
                            Text(
                              [
                                _kind(c),
                                if (c.hardName.isNotEmpty) c.hardName,
                                if (!c.synced) 'carregando',
                              ].join(', '),
                              style: t(11.5, c: C.muted),
                            ),
                          ],
                        ),
                      ),
                    ),
                    for (final tb in tabs) ...[
                      Btn(
                        label: switch (tb) {
                          _Tab.main => 'MAIN',
                          _Tab.dyn => 'DYN',
                          _Tab.eq => 'EQ',
                          _Tab.sends => 'ENVIOS',
                        },
                        on: tab == tb,
                        onTap: () => setState(() => tab = tb),
                      ),
                      const SizedBox(width: 6),
                    ],
                    const SizedBox(width: 6),
                    Btn(label: 'Fino', on: fine, onTap: () => setState(() => fine = !fine)),
                  ],
                ),
              ),
            ),
            const Divider(height: 1, color: C.line),
            Expanded(
              child: switch (tab) {
                _Tab.main => _MainTab(n: n, fine: fine),
                _Tab.dyn => _DynTab(n: n, fine: fine),
                _Tab.eq => _EqTab(
                    n: n,
                    fine: fine,
                    canPaste: _eqClipboard != null && _eqClipboard != n,
                    onCopy: () => setState(() => _eqClipboard = n),
                    onPaste: () => e.pasteEq(_eqClipboard!, n),
                  ),
                _Tab.sends => _SendsTab(n: n, fine: fine),
              },
            ),
          ],
        ),
      ),
    );
  }

  static String _kind(Channel c) => switch (c.type) {
        ChType.input => 'Entrada ${c.sub + 1}',
        ChType.stin => 'Entrada estéreo ${c.sub ~/ 2 + 1}${c.sub.isEven ? 'L' : 'R'}',
        ChType.mix => 'Mix ${c.sub + 1}',
        ChType.matrix => 'Matriz ${c.sub + 1}',
        ChType.stereo => 'Stereo',
        _ => 'Canal',
      };

  Future<void> _rename(BuildContext context, Engine e) async {
    final ctrl = TextEditingController(text: e.name(n));
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: C.line)),
        title: Text('Nome do canal', style: t(16, w: FontWeight.w600)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 8,
          style: t(15),
          decoration: const InputDecoration(counterText: ''),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          Btn(label: 'Cancelar', onTap: () => Navigator.pop(ctx)),
          Btn(label: 'Salvar', primary: true, onTap: () => Navigator.pop(ctx, ctrl.text)),
        ],
      ),
    );
    if (name != null && name.trim().isNotEmpty) e.setName(n, name.trim());
  }
}

// ======================================================================== MAIN

class _MainTab extends StatelessWidget {
  final int n;
  final bool fine;
  const _MainTab({required this.n, required this.fine});

  @override
  Widget build(BuildContext context) {
    final e = EngineScope.of(context);
    final s = e.settings;
    final c = e.ch[n];
    final isInput = c.type == ChType.input || c.type == ChType.stin;
    final bus = e.isBusMaster(n);
    final on = e.value(n, P.on) != 0;
    Widget toggle(String label, int p, {int? index}) =>
        Btn(label: label, on: e.value(n, p, index) != 0, onTap: () => e.toggle(n, p, index: index));

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // fader do canal
        SizedBox(
          width: 110,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Column(
              children: [
                Expanded(
                  child: LevelFader(
                    value: e.value(n, P.fader),
                    bus: bus,
                    fine: fine,
                    snap: s.snap,
                    holdMs: s.faderDelayMs,
                    active: on,
                    semanticLabel: 'Fader',
                    meterTick: s.useMeters ? e.meterTick : null,
                    meter: () => e.meter(n),
                    onChanged: (v) => e.setParam(n, P.fader, v),
                  ),
                ),
                const SizedBox(height: 6),
                Text(fmt.faderDb(e.value(n, P.fader), bus: bus), style: t(12, w: FontWeight.w600)),
                const SizedBox(height: 6),
                Btn(label: 'ON', on: on, accent: true, width: double.infinity, onTap: () => e.toggle(n, P.on)),
              ],
            ),
          ),
        ),
        const VerticalDivider(width: 1, color: C.line),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 22,
                  runSpacing: 16,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    if (isInput)
                      Knob(
                        title: 'GANHO',
                        value: e.value(n, P.ha),
                        min: 0,
                        max: 72,
                        size: 54,
                        twirl: s.twirl,
                        fine: fine,
                        holdMs: s.faderDelayMs,
                        label: fmt.ha,
                        onChanged: (v) => e.setParam(n, P.ha, v),
                      ),
                    if (c.type != ChType.stereo)
                      Knob(
                        title: c.type == ChType.stin ? 'BALANÇO' : 'PAN',
                        value: e.value(n, P.pan),
                        min: -63,
                        max: 63,
                        size: 54,
                        bipolar: true,
                        twirl: s.twirl,
                        fine: fine,
                        holdMs: s.faderDelayMs,
                        label: fmt.pan,
                        onChanged: (v) => e.setParam(n, P.pan, v),
                      ),
                    if (isInput)
                      Column(mainAxisSize: MainAxisSize.min, children: [
                        toggle('+48V', P.phantom),
                        const SizedBox(height: 8),
                        toggle('FASE', P.phase),
                      ]),
                    if (c.type != ChType.stereo)
                      Column(mainAxisSize: MainAxisSize.min, children: [
                        toggle('STEREO', P.toStereoOn),
                        const SizedBox(height: 8),
                        toggle('MONO', P.toMonoOn),
                      ]),
                    Column(mainAxisSize: MainAxisSize.min, children: [
                      toggle('CUE', P.cue),
                    ]),
                  ],
                ),
                const SizedBox(height: 22),
                Text('Grupos de mute', style: t(12, c: C.muted, w: FontWeight.w600)),
                const SizedBox(height: 8),
                Row(children: [
                  for (int g = 0; g < 8; g++) ...[
                    if (g > 0) const SizedBox(width: 6),
                    SizedBox(width: 44, child: toggle('${g + 1}', P.muteGroup, index: g)),
                  ],
                ]),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ======================================================================== DYN

class _DynTab extends StatelessWidget {
  final int n;
  final bool fine;
  const _DynTab({required this.n, required this.fine});

  @override
  Widget build(BuildContext context) {
    final e = EngineScope.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _DynBlock(e: e, n: n, fine: fine, second: false)),
        const VerticalDivider(width: 1, color: C.line),
        Expanded(child: _DynBlock(e: e, n: n, fine: fine, second: true)),
      ],
    );
  }
}

class _DynBlock extends StatelessWidget {
  final Engine e;
  final int n;
  final bool fine, second;
  const _DynBlock({required this.e, required this.n, required this.fine, required this.second});

  @override
  Widget build(BuildContext context) {
    final s = e.settings;
    final onP = second ? P.dyn1On : P.dyn0On;
    final typeP = second ? P.dyn1Type : P.dyn0Type;
    final grP = second ? P.meterDyn1Gr : P.meterDyn0Gr;
    final type = e.value(n, typeP).clamp(0, fmt.dynTypes.length - 1);
    Widget knob(String title, int p, String Function(int) label, {bool bip = false}) => Knob(
          title: title,
          value: e.value(n, p),
          min: Ranges.minOf(p),
          max: Ranges.maxOf(p),
          size: 46,
          bipolar: bip,
          twirl: s.twirl,
          fine: fine,
          holdMs: s.faderDelayMs,
          label: label,
          onChanged: (v) => e.setParam(n, p, v),
        );
    final knobs = second
        ? [
            knob('THRESH', P.dyn1Threshold, fmt.div10),
            knob('RATIO', P.dyn1Ratio, fmt.ratio),
            knob('ATTACK', P.dyn1Attack, fmt.ms),
            knob('RELEASE', P.dyn1Release, (v) => '$v'),
            knob('GANHO', P.dyn1Gain, fmt.div10),
            knob('KNEE', P.dyn1Knee, fmt.knee),
          ]
        : [
            knob('THRESH', P.dyn0Threshold, fmt.div10),
            knob('RANGE', P.dyn0Range, fmt.range),
            knob('ATTACK', P.dyn0Attack, fmt.ms),
            knob('HOLD', P.dyn0Hold, (v) => '$v'),
            knob('DECAY', P.dyn0Decay, (v) => '$v'),
          ];
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Text(second ? 'DINÂMICA 2' : 'DINÂMICA 1', style: t(12, c: C.muted, w: FontWeight.w600)),
                  const Spacer(),
                  Btn(
                    label: fmt.dynTypes[type],
                    icon: Icons.unfold_more,
                    onTap: () => _pickType(context, typeP, type),
                  ),
                  const SizedBox(width: 6),
                  Btn(label: 'ON', on: e.value(n, onP) != 0, accent: true, onTap: () => e.toggle(n, onP)),
                ]),
                const SizedBox(height: 14),
                Expanded(
                  child: SingleChildScrollView(
                    child: Wrap(spacing: 16, runSpacing: 14, children: knobs),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(children: [
            Text('GR', style: t(10, c: C.muted, w: FontWeight.w600)),
            const SizedBox(height: 4),
            Expanded(
              child: MeterBar(
                tick: e.meterTick,
                inverted: true,
                read: () => e.ch[n].meters[grP] ?? 128,
              ),
            ),
          ]),
        ],
      ),
    );
  }

  Future<void> _pickType(BuildContext context, int param, int cur) async {
    final v = await showSheet<int>(
      context,
      (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SheetHeader('Tipo de dinâmica'),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (int i = 0; i < fmt.dynTypes.length; i++)
                Btn(label: fmt.dynTypes[i], on: i == cur, width: 100, onTap: () => Navigator.pop(ctx, i)),
            ]),
          ),
        ],
      ),
    );
    if (v != null) e.setParam(n, param, v);
  }
}

// ======================================================================== EQ

class _EqTab extends StatefulWidget {
  final int n;
  final bool fine;
  final bool canPaste;
  final VoidCallback onCopy, onPaste;
  const _EqTab(
      {required this.n, required this.fine, required this.canPaste, required this.onCopy, required this.onPaste});
  @override
  State<_EqTab> createState() => _EqTabState();
}

class _EqTabState extends State<_EqTab> {
  int band = 1; // 0..3, comeca no HI-MID como o APK

  static const names = ['LOW', 'LO-MID', 'HI-MID', 'HIGH'];
  static const q = [P.eq1Q, P.eq2Q, P.eq3Q, P.eq4Q];
  static const f = [P.eq1F, P.eq2F, P.eq3F, P.eq4F];
  static const g = [P.eq1G, P.eq2G, P.eq3G, P.eq4G];

  @override
  Widget build(BuildContext context) {
    final e = EngineScope.of(context);
    final s = e.settings;
    final n = widget.n;
    final fine = widget.fine;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 5,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            child: Column(
              children: [
                Expanded(
                  child: CustomPaint(
                    painter: _EqCurve(
                      [for (int i = 0; i < 4; i++) (e.value(n, f[i]), e.value(n, g[i]), e.value(n, q[i]))],
                      band,
                      e.value(n, P.eqOn) != 0,
                      e.value(n, P.eqHpfOn) != 0 ? e.value(n, P.eqHpfFreq) : null,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  for (int i = 3; i >= 0; i--) ...[
                    Expanded(child: Btn(label: names[i], on: band == i, onTap: () => setState(() => band = i))),
                    if (i > 0) const SizedBox(width: 6),
                  ],
                ]),
              ],
            ),
          ),
        ),
        const VerticalDivider(width: 1, color: C.line),
        Expanded(
          flex: 4,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(spacing: 6, runSpacing: 6, children: [
                  Btn(label: 'EQ ON', on: e.value(n, P.eqOn) != 0, accent: true, onTap: () => e.toggle(n, P.eqOn)),
                  Btn(label: 'Zerar', onTap: () => e.flattenEq(n)),
                  Btn(label: 'Copiar', onTap: widget.onCopy),
                  Btn(label: 'Colar', onTap: widget.canPaste ? widget.onPaste : null),
                ]),
                const SizedBox(height: 10),
                HSlider(
                  title: 'GANHO ${names[band]}',
                  value: e.value(n, g[band]),
                  min: -180,
                  max: 180,
                  bipolar: true,
                  fine: fine,
                  holdMs: s.faderDelayMs,
                  label: fmt.div10,
                  onChanged: (v) => e.setParam(n, g[band], v),
                ),
                HSlider(
                  title: 'FREQUÊNCIA',
                  value: e.value(n, f[band]),
                  min: 4,
                  max: 124,
                  fine: fine,
                  holdMs: s.faderDelayMs,
                  label: fmt.freq,
                  onChanged: (v) => e.setParam(n, f[band], v),
                ),
                HSlider(
                  title: 'Q',
                  value: e.value(n, q[band]),
                  min: 0,
                  max: 40,
                  fine: fine,
                  holdMs: s.faderDelayMs,
                  label: fmt.q,
                  onChanged: (v) => e.setParam(n, q[band], v),
                ),
                const SizedBox(height: 6),
                const Divider(height: 1, color: C.line),
                const SizedBox(height: 6),
                HSlider(
                  title: 'ATENUADOR',
                  value: e.value(n, P.eqAtt),
                  min: -960,
                  max: 240,
                  fine: fine,
                  holdMs: s.faderDelayMs,
                  label: fmt.div10,
                  onChanged: (v) => e.setParam(n, P.eqAtt, v),
                ),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Btn(label: 'HPF', on: e.value(n, P.eqHpfOn) != 0, onTap: () => e.toggle(n, P.eqHpfOn)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: HSlider(
                      title: 'CORTE HPF',
                      value: e.value(n, P.eqHpfFreq),
                      min: 4,
                      max: 63,
                      fine: fine,
                      holdMs: s.faderDelayMs,
                      label: fmt.freq,
                      onChanged: (v) => e.setParam(n, P.eqHpfFreq, v),
                    ),
                  ),
                ]),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Curva aproximada do EQ (so para visualizar).
class _EqCurve extends CustomPainter {
  final List<(int, int, int)> bands; // (freq idx, ganho x10, q idx)
  final int selected;
  final bool on;
  final int? hpf;
  _EqCurve(this.bands, this.selected, this.on, this.hpf);

  static double hz(int idx) => 20 * math.pow(2, (idx - 4) / 12.0).toDouble();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..color = C.line;
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)), border);
    final grid = Paint()..color = C.line.withValues(alpha: 0.6);
    for (final f in [100, 1000, 10000]) {
      final x = w * (math.log(f / 20) / math.log(1000));
      canvas.drawLine(Offset(x, 0), Offset(x, h), grid);
    }
    canvas.drawLine(Offset(0, h / 2), Offset(w, h / 2), grid);

    double gainAt(double fHz) {
      double sum = 0;
      for (final (fi, g, qi) in bands) {
        final f0 = hz(fi);
        final qv = 0.3 + (40 - qi.clamp(0, 40)) / 40 * 6;
        final x = math.log(fHz / f0) / math.ln2;
        sum += (g / 10) * math.exp(-(x * x) * qv * 0.8);
      }
      if (hpf != null) {
        final fc = hz(hpf!);
        if (fHz < fc) sum -= 12 * (math.log(fc / fHz) / math.ln2);
      }
      return sum;
    }

    final path = Path();
    for (int i = 0; i <= 120; i++) {
      final x = w * i / 120;
      final fHz = 20 * math.pow(1000, i / 120).toDouble();
      final db = gainAt(fHz).clamp(-20.0, 20.0);
      final y = h / 2 - db / 20 * (h / 2 - 8);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = on ? C.accent : C.dim);
    for (int i = 0; i < bands.length; i++) {
      final (fi, g, _) = bands[i];
      final x = w * (math.log(hz(fi) / 20) / math.log(1000)).clamp(0.0, 1.0);
      final y = h / 2 - (g / 10).clamp(-20, 20) / 20 * (h / 2 - 8);
      canvas.drawCircle(Offset(x, y), i == selected ? 6 : 4, Paint()..color = i == selected ? C.text : C.muted);
    }
  }

  @override
  bool shouldRepaint(_EqCurve o) => true;
}

// ======================================================================== ENVIOS

class _SendsTab extends StatelessWidget {
  final int n;
  final bool fine;
  const _SendsTab({required this.n, required this.fine});

  @override
  Widget build(BuildContext context) {
    final e = EngineScope.of(context);
    final s = e.sys!;
    final a = e.access;
    final st = e.settings;
    final rows = <(bool, int)>[
      for (int i = 0; i < s.maxMix; i++)
        if (a == null || a.mix(i) || a.masters) (false, i),
      for (int i = 0; i < s.maxMatrix; i++)
        if (a == null || a.matrix(i) || a.masters) (true, i),
    ];
    if (rows.isEmpty) {
      return const Center(child: StatusLine(Icons.lock_outline, 'Sem acesso a nenhuma mix.'));
    }
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.all(10),
      itemCount: rows.length,
      separatorBuilder: (_, _) => const SizedBox(width: 6),
      itemBuilder: (ctx, i) {
        final (matrix, k) = rows[i];
        final lvl = matrix ? P.sendToMatrix : P.sendToMix;
        final onP = matrix ? P.sendToMatrixOn : P.sendToMixOn;
        final preP = matrix ? P.sendToMatrixPre : P.sendToMixPre;
        final panP = matrix ? P.sendToMatrixPan : P.sendToMixPan;
        final v = e.value(n, lvl, k);
        final on = e.value(n, onP, k) != 0;
        return SizedBox(
          width: 74,
          child: Column(children: [
            Container(
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(border: Border.all(color: C.line), borderRadius: BorderRadius.circular(7)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(matrix ? e.matrixName(k) : e.busName(k),
                    maxLines: 1, overflow: TextOverflow.clip, style: t(11.5, w: FontWeight.w600)),
                Text(matrix ? 'MTX ${k + 1}' : 'MIX ${k + 1}', style: t(9, c: C.dim)),
              ]),
            ),
            const SizedBox(height: 5),
            Btn(
              label: e.value(n, preP, k) != 0 ? 'PRE' : 'POST',
              on: e.value(n, preP, k) != 0,
              height: 26,
              fontSize: 11,
              width: double.infinity,
              onTap: () => e.toggle(n, preP, index: k),
            ),
            const SizedBox(height: 6),
            Knob(
              value: e.value(n, panP, k),
              min: -63,
              max: 63,
              bipolar: true,
              size: 36,
              twirl: st.twirl,
              fine: fine,
              holdMs: st.faderDelayMs,
              label: fmt.pan,
              onChanged: (x) => e.setParam(n, panP, x, index: k),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: LevelFader(
                value: v,
                fine: fine,
                snap: st.snap,
                holdMs: st.faderDelayMs,
                active: on,
                onChanged: (x) => e.setParam(n, lvl, x, index: k),
              ),
            ),
            Text(fmt.faderDb(v), style: t(11, w: FontWeight.w600, c: C.muted)),
            const SizedBox(height: 4),
            Btn(label: 'ON', on: on, accent: true, height: 30, width: double.infinity, onTap: () => e.toggle(n, onP, index: k)),
          ]),
        );
      },
    );
  }
}
