// Fader, knob, slider horizontal e medidor, desenhados a mao.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../engine/format.dart' as fmt;
import '../engine/model.dart';
import '../engine/tables.dart' as tb;
import 'theme.dart';

/// Envia no maximo a cada [gap], sempre mandando o ultimo valor.
class Throttle {
  final Duration gap;
  Timer? _timer;
  int? _pending;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);
  Throttle([this.gap = const Duration(milliseconds: 30)]);

  void call(int v, void Function(int) send) {
    final now = DateTime.now();
    if (now.difference(_last) >= gap) {
      _last = now;
      _pending = null;
      send(v);
      return;
    }
    _pending = v;
    _timer ??= Timer(gap - now.difference(_last), () {
      _timer = null;
      final p = _pending;
      _pending = null;
      if (p != null) {
        _last = DateTime.now();
        send(p);
      }
    });
  }

  void dispose() => _timer?.cancel();
}

/// Mantem o valor local enquanto mexe e por [holdMs] depois de soltar,
/// para a resposta da mesa não puxar o controle de volta (Fader Delay).
mixin HoldValue<T extends StatefulWidget> on State<T> {
  int? local;
  DateTime? _releasedAt;
  bool dragging = false;
  int get holdMs;

  int shown(int remote) {
    if (local == null) return remote;
    if (dragging) return local!;
    final r = _releasedAt;
    if (r != null && DateTime.now().difference(r).inMilliseconds < holdMs) {
      return local!;
    }
    return remote;
  }

  void startHold(int v) {
    dragging = true;
    local = v;
  }

  void release() {
    dragging = false;
    _releasedAt = DateTime.now();
    Future.delayed(Duration(milliseconds: holdMs + 20), () {
      if (mounted && !dragging) setState(() => local = null);
    });
  }
}

// ======================================================================== fader

class LevelFader extends StatefulWidget {
  final int value; // 0..1023
  final ValueChanged<int> onChanged;
  final bool bus;
  final ValueNotifier<int>? meterTick;
  final int Function()? meter;
  final bool fine;
  final SnapMode snap;
  final int holdMs;
  final bool active;
  final String? semanticLabel;
  const LevelFader({
    super.key,
    required this.value,
    required this.onChanged,
    this.bus = false,
    this.meterTick,
    this.meter,
    this.fine = false,
    this.snap = SnapMode.maybe,
    this.holdMs = 150,
    this.active = true,
    this.semanticLabel,
  });

  @override
  State<LevelFader> createState() => _LevelFaderState();
}


class _LevelFaderState extends State<LevelFader> with HoldValue {
  final _throttle = Throttle();
  double _pos = 0; // posicao 0..1023 durante o arraste
  bool _grabbed = false;
  static const double capH = 26;

  @override
  int get holdMs => widget.holdMs;

  @override
  void dispose() {
    _throttle.dispose();
    super.dispose();
  }

  void _emit(int v) {
    setState(() => local = v);
    _throttle(v, widget.onChanged);
  }

  double _yToPos(double y, double h) => ((h - capH / 2 - y) / (h - capH)).clamp(0.0, 1.0) * 1023;

  void _down(Offset p, double h) {
    if (!widget.active || widget.snap == SnapMode.lock) return;
    final cur = fmt.faderPos(shown(widget.value));
    final capY = (h - capH) * (1 - cur / 1023) + capH / 2;
    final near = (p.dy - capY).abs() <= capH * 1.2;
    switch (widget.snap) {
      case SnapMode.lock:
        return;
      case SnapMode.never:
        _grabbed = true;
        _pos = cur;
        break;
      case SnapMode.maybe:
        _grabbed = near;
        _pos = cur;
        break;
      case SnapMode.always:
        _grabbed = true;
        _pos = near ? cur : _yToPos(p.dy, h);
        break;
    }
    if (_grabbed) {
      startHold(fmt.faderValueAt(_pos));
      HapticFeedback.selectionClick();
      if (widget.snap == SnapMode.always && !near) _emit(fmt.faderValueAt(_pos));
    }
  }

  void _move(double dy, double h) {
    if (!_grabbed) return;
    final scale = widget.fine ? 0.2 : 1.0;
    _pos = (_pos - dy / (h - capH) * 1023 * scale).clamp(0.0, 1023.0);
    final v = fmt.faderValueAt(_pos);
    if (v != local) {
      // marca 0 dB com um toque leve
      final db = (widget.bus ? tb.dbMapBus : tb.dbMap)[v];
      final prev = (widget.bus ? tb.dbMapBus : tb.dbMap)[local ?? v];
      if ((db >= 0) != (prev >= 0)) HapticFeedback.lightImpact();
      _emit(v);
    }
  }

  void _up() {
    if (!_grabbed) return;
    _grabbed = false;
    release();
  }

  @override
  Widget build(BuildContext context) {
    final v = shown(widget.value);
    return Semantics(
      label: widget.semanticLabel,
      value: '${fmt.faderDb(v, bus: widget.bus)} dB',
      slider: true,
      child: LayoutBuilder(builder: (ctx, box) {
        final h = box.maxHeight;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: (d) => _down(d.localPosition, h),
          onVerticalDragUpdate: (d) => _move(d.delta.dy, h),
          onVerticalDragEnd: (_) => _up(),
          onVerticalDragCancel: _up,
          child: RepaintBoundary(
            child: widget.meterTick == null
                ? CustomPaint(
                    size: Size(box.maxWidth, h),
                    painter: _FaderPainter(fmt.faderPos(v), widget.bus, 0, widget.active, dragging),
                  )
                : ValueListenableBuilder<int>(
                    valueListenable: widget.meterTick!,
                    builder: (_, _, _) => CustomPaint(
                      size: Size(box.maxWidth, h),
                      painter: _FaderPainter(fmt.faderPos(v), widget.bus, widget.meter?.call() ?? 0,
                          widget.active, dragging),
                    ),
                  ),
          ),
        );
      }),
    );
  }
}

/// Posicoes das marcas de dB na escala.
final Map<bool, List<(String, double)>> _ticks = {
  for (final bus in [false, true])
    bus: [
      for (final db in bus ? [0, -10, -20, -30, -40, -60] : [10, 5, 0, -10, -20, -30, -50])
        () {
          final m = bus ? tb.dbMapBus : tb.dbMap;
          var idx = 0;
          for (int i = 0; i < m.length; i++) {
            if (m[i] <= db) idx = i;
          }
          return (db > 0 ? '+$db' : '$db', tb.faderMap[idx]);
        }()
    ]
};

class _FaderPainter extends CustomPainter {
  final double pos;
  final bool bus;
  final int meter;
  final bool active;
  final bool dragging;
  _FaderPainter(this.pos, this.bus, this.meter, this.active, this.dragging);

  @override
  void paint(Canvas canvas, Size size) {
    const capH = _LevelFaderState.capH;
    final w = size.width, h = size.height;
    final showScale = w > 52;
    final capW = math.min(w - 10, showScale ? 30.0 : 40.0);
    final cx = showScale ? w * 0.56 : w / 2;
    final top = capH / 2, bottom = h - capH / 2;
    double yOf(double p) => bottom - (bottom - top) * (p / 1023);

    // escala
    final tickPaint = Paint()
      ..color = C.line
      ..strokeWidth = 1;
    final tp = TextPainter(textDirection: TextDirection.ltr);
    for (final (label, p) in _ticks[bus]!) {
      final y = yOf(p);
      canvas.drawLine(Offset(cx - capW / 2 - 4, y), Offset(cx - capW / 2 - 1, y), tickPaint);
      tp.text = TextSpan(text: label, style: t(8.5, c: label == '0' ? C.muted : C.dim, w: FontWeight.w500));
      tp.layout();
      if (showScale) tp.paint(canvas, Offset(cx - capW / 2 - 6 - tp.width, y - tp.height / 2));
    }

    // trilho
    final rail = RRect.fromRectAndRadius(
        Rect.fromLTRB(cx - 2, top, cx + 2, bottom), const Radius.circular(2));
    canvas.drawRRect(rail, Paint()..color = C.line);
    final fill = RRect.fromRectAndRadius(
        Rect.fromLTRB(cx - 2, yOf(pos), cx + 2, bottom), const Radius.circular(2));
    canvas.drawRRect(fill, Paint()..color = active ? C.lineStrong : C.line);

    // medidor
    final mx = cx + capW / 2 + 3;
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTRB(mx, top, mx + 3, bottom), const Radius.circular(1.5)),
        Paint()..color = C.raised);
    if (meter > 0) {
      final frac = (meter / 128).clamp(0.0, 1.0);
      final my = bottom - (bottom - top) * frac;
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTRB(mx, my, mx + 3, bottom), const Radius.circular(1.5)),
          Paint()..color = frac > 0.95 ? C.text : C.accent);
    }

    // capa
    final y = yOf(pos);
    final cap = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, y), width: capW, height: capH), const Radius.circular(5));
    canvas.drawRRect(cap, Paint()..color = active ? (dragging ? C.text : const Color(0xFFDADADA)) : C.dim);
    canvas.drawLine(Offset(cx - capW / 2 + 5, y), Offset(cx + capW / 2 - 5, y),
        Paint()
          ..color = C.bg
          ..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(_FaderPainter o) =>
      o.pos != pos || o.meter != meter || o.active != active || o.dragging != dragging || o.bus != bus;
}

// ======================================================================== knob

class Knob extends StatefulWidget {
  final int value, min, max;
  final ValueChanged<int> onChanged;
  final String Function(int) label;
  final String? title;
  final bool twirl;
  final bool fine;
  final double size;
  final int holdMs;
  final bool bipolar;
  final bool enabled;
  const Knob({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.label,
    this.title,
    this.twirl = true,
    this.fine = false,
    this.size = 44,
    this.holdMs = 150,
    this.bipolar = false,
    this.enabled = true,
  });

  @override
  State<Knob> createState() => _KnobState();
}

class _KnobState extends State<Knob> with HoldValue {
  final _throttle = Throttle();
  double _acc = 0;
  double? _lastAngle;

  @override
  int get holdMs => widget.holdMs;

  @override
  void dispose() {
    _throttle.dispose();
    super.dispose();
  }

  void _set(double v) {
    final iv = v.round().clamp(widget.min, widget.max);
    if (iv != local) {
      setState(() => local = iv);
      _throttle(iv, widget.onChanged);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = shown(widget.value);
    final span = (widget.max - widget.min).toDouble();
    final frac = span == 0 ? 0.0 : (v - widget.min) / span;
    final s = widget.size;
    return Semantics(
      label: widget.title,
      value: widget.label(v),
      slider: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.title != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(widget.title!, style: t(10, c: C.muted, w: FontWeight.w600, ls: 0.2)),
            ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: widget.enabled
                ? (d) {
                    startHold(v);
                    _acc = v.toDouble();
                    _lastAngle = null;
                    HapticFeedback.selectionClick();
                  }
                : null,
            onPanUpdate: widget.enabled
                ? (d) {
                    final k = widget.fine ? 0.2 : 1.0;
                    if (widget.twirl) {
                      final c = Offset(s / 2, s / 2);
                      final a = math.atan2(d.localPosition.dy - c.dy, d.localPosition.dx - c.dx);
                      if (_lastAngle != null && (d.localPosition - c).distance > 6) {
                        var da = a - _lastAngle!;
                        if (da > math.pi) da -= 2 * math.pi;
                        if (da < -math.pi) da += 2 * math.pi;
                        _acc = (_acc + da / (1.5 * math.pi) * span * k)
                            .clamp(widget.min.toDouble(), widget.max.toDouble());
                        _set(_acc);
                      }
                      _lastAngle = a;
                    } else {
                      _acc = (_acc - d.delta.dy / 160 * span * k + d.delta.dx / 160 * span * k)
                          .clamp(widget.min.toDouble(), widget.max.toDouble());
                      _set(_acc);
                    }
                  }
                : null,
            onPanEnd: widget.enabled ? (_) => release() : null,
            onDoubleTap: widget.enabled && widget.bipolar
                ? () {
                    startHold(0);
                    _set(0);
                    release();
                  }
                : null,
            child: CustomPaint(
              size: Size(s, s),
              painter: _KnobPainter(frac, widget.bipolar, widget.enabled, dragging),
            ),
          ),
          const SizedBox(height: 4),
          Text(widget.label(v), style: t(11, c: widget.enabled ? C.text : C.dim, w: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _KnobPainter extends CustomPainter {
  final double frac;
  final bool bipolar, enabled, active;
  _KnobPainter(this.frac, this.bipolar, this.enabled, this.active);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 3;
    const start = math.pi * 0.75, sweep = math.pi * 1.5;
    final rect = Rect.fromCircle(center: c, radius: r);
    final bg = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = C.line;
    canvas.drawArc(rect, start, sweep, false, bg);
    final fg = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = enabled ? (active ? C.accent : C.text) : C.dim;
    if (bipolar) {
      final mid = start + sweep / 2;
      final a = start + sweep * frac;
      canvas.drawArc(rect, math.min(mid, a), (a - mid).abs(), false, fg);
    } else {
      canvas.drawArc(rect, start, sweep * frac, false, fg);
    }
    canvas.drawCircle(c, r - 7, Paint()..color = C.raised);
    canvas.drawCircle(
        c,
        r - 7,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = C.line);
    final a = start + sweep * frac;
    final p1 = c + Offset(math.cos(a), math.sin(a)) * (r - 16);
    final p2 = c + Offset(math.cos(a), math.sin(a)) * (r - 8);
    canvas.drawLine(
        p1,
        p2,
        Paint()
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = enabled ? C.text : C.dim);
  }

  @override
  bool shouldRepaint(_KnobPainter o) =>
      o.frac != frac || o.enabled != enabled || o.active != active;
}

// ======================================================================== slider horizontal

class HSlider extends StatefulWidget {
  final String title;
  final int value, min, max;
  final ValueChanged<int> onChanged;
  final String Function(int) label;
  final bool fine;
  final bool bipolar;
  final int holdMs;
  const HSlider({
    super.key,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.label,
    this.fine = false,
    this.bipolar = false,
    this.holdMs = 150,
  });

  @override
  State<HSlider> createState() => _HSliderState();
}

class _HSliderState extends State<HSlider> with HoldValue {
  final _throttle = Throttle();
  double _acc = 0;

  @override
  int get holdMs => widget.holdMs;

  @override
  void dispose() {
    _throttle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = shown(widget.value);
    final span = (widget.max - widget.min).toDouble();
    final frac = span == 0 ? 0.0 : (v - widget.min) / span;
    return Semantics(
      label: widget.title,
      value: widget.label(v),
      slider: true,
      child: LayoutBuilder(builder: (ctx, box) {
        final w = box.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) {
            startHold(v);
            _acc = v.toDouble();
          },
          onHorizontalDragUpdate: (d) {
            final k = widget.fine ? 0.2 : 1.0;
            _acc = (_acc + d.delta.dx / w * span * k).clamp(widget.min.toDouble(), widget.max.toDouble());
            final iv = _acc.round();
            if (iv != local) {
              setState(() => local = iv);
              _throttle(iv, widget.onChanged);
            }
          },
          onHorizontalDragEnd: (_) => release(),
          child: SizedBox(
            height: 40,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Text(widget.title, style: t(11, c: C.muted, w: FontWeight.w600)),
                    const Spacer(),
                    Text(widget.label(v), style: t(12, w: FontWeight.w600)),
                  ],
                ),
                const SizedBox(height: 6),
                CustomPaint(
                  size: Size(w, 6),
                  painter: _HPainter(frac, widget.bipolar, dragging),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }
}

class _HPainter extends CustomPainter {
  final double frac;
  final bool bipolar, active;
  _HPainter(this.frac, this.bipolar, this.active);
  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTRB(0, y - 2, size.width, y + 2), const Radius.circular(2)),
        Paint()..color = C.line);
    final x = size.width * frac;
    final from = bipolar ? size.width / 2 : 0.0;
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTRB(math.min(from, x), y - 2, math.max(from, x), y + 2), const Radius.circular(2)),
        Paint()..color = active ? C.accent : C.text);
    canvas.drawCircle(Offset(x, y), 6, Paint()..color = C.text);
  }

  @override
  bool shouldRepaint(_HPainter o) => o.frac != frac || o.active != active;
}

/// Barra vertical de medidor (sem fader).
class MeterBar extends StatelessWidget {
  final ValueNotifier<int> tick;
  final int Function() read;
  final double width;
  final bool inverted;
  const MeterBar({super.key, required this.tick, required this.read, this.width = 6, this.inverted = false});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: tick,
        builder: (_, _, _) {
          final f = (read() / 128).clamp(0.0, 1.0);
          return Container(
            width: width,
            decoration: BoxDecoration(color: C.raised, borderRadius: BorderRadius.circular(2)),
            alignment: inverted ? Alignment.topCenter : Alignment.bottomCenter,
            child: FractionallySizedBox(
              heightFactor: inverted ? 1 - f : f,
              child: Container(
                decoration: BoxDecoration(
                    color: inverted ? C.warn : C.accent, borderRadius: BorderRadius.circular(2)),
              ),
            ),
          );
        },
      );
}
