// Tela principal (ActivityFaders): camadas, faixas de canal e barra de cima.
import 'dart:async';

import 'package:flutter/material.dart';

import '../engine/engine.dart';
import '../engine/format.dart' as fmt;
import '../engine/model.dart';
import '../proto/faderspeak.dart';
import 'channel.dart';
import 'controls.dart';
import 'geq.dart';
import 'outputs.dart';
import 'scope.dart';
import 'setup.dart';
import 'sheets.dart';
import 'theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  StreamSubscription<String>? _notes;
  bool _fine = false;
  DisplayMode _display = DisplayMode.normal;
  bool _pickOpen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _notes ??= EngineScope.read(context).notices.listen((msg) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 3)));
    });
  }

  @override
  void dispose() {
    _notes?.cancel();
    super.dispose();
  }

  void _maybePickMix(Engine e) {
    if (!e.needPickMix || _pickOpen || !e.online) return;
    _pickOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await showPickMix(context, forced: true);
      _pickOpen = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final e = EngineScope.of(context);
    _maybePickMix(e);
    return Scaffold(
      body: SafeArea(
        left: true,
        right: true,
        child: e.sys == null || (!e.online && e.ch.isEmpty)
            ? const _Offline()
            : Row(
                children: [
                  _LayerRail(e: e),
                  const VerticalDivider(width: 1, color: C.line),
                  Expanded(
                    child: Column(
                      children: [
                        _TopBar(
                          e: e,
                          fine: _fine,
                          display: _display,
                          onFine: () => setState(() => _fine = !_fine),
                          onDisplay: () => setState(() =>
                              _display = DisplayMode.values[(_display.index + 1) % DisplayMode.values.length]),
                        ),
                        const Divider(height: 1, color: C.line),
                        Expanded(
                          child: e.layer == Layer.outputs
                              ? OutputsView(fine: _fine)
                              : _Strips(e: e, fine: _fine, display: _display),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

// ======================================================================== desconectado

class _Offline extends StatelessWidget {
  const _Offline();
  @override
  Widget build(BuildContext context) {
    final e = EngineScope.of(context);
    final s = e.settings;
    final connecting = e.state != ConnState.offline;
    final server = s.host.isEmpty
        ? 'Nenhum servidor configurado'
        : (s.host.toLowerCase() == 'demo' ? 'Modo demonstração' : '${s.host}:${s.port}');
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.headphones_outlined, size: 20, color: C.text),
              const SizedBox(width: 10),
              Text('Retorno', style: t(24, w: FontWeight.w700, ls: -0.8)),
            ]),
            const SizedBox(height: 6),
            Text('Ajuste o seu fone direto da mesa.', style: t(14, c: C.muted)),
            const SizedBox(height: 22),
            StatusLine(Icons.dns_outlined, s.user.isEmpty ? server : '$server, ${s.user}'),
            if (e.lastError.isNotEmpty) ...[
              const SizedBox(height: 6),
              StatusLine(Icons.error_outline, e.lastError, color: C.warn),
            ],
            const SizedBox(height: 18),
            Row(children: [
              Expanded(
                child: Btn(
                  label: connecting ? 'Conectando...' : 'Conectar',
                  primary: true,
                  height: 42,
                  fontSize: 14,
                  onTap: connecting || s.host.isEmpty ? null : () => e.connect(),
                ),
              ),
              const SizedBox(width: 10),
              Btn(
                icon: Icons.tune,
                label: 'Configurar',
                height: 42,
                onTap: () => openSetup(context),
              ),
            ]),
            if (connecting) ...[
              const SizedBox(height: 10),
              GestureDetector(
                onTap: () => e.disconnect(),
                child: Text('Cancelar', style: t(13, c: C.muted)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ======================================================================== barra de camadas

class _LayerRail extends StatelessWidget {
  final Engine e;
  const _LayerRail({required this.e});

  static const _labels = {
    Layer.inputs1: '1-32',
    Layer.inputs2: '33-64',
    Layer.stin: 'ST IN',
    Layer.master: 'Master',
    Layer.custom: 'Meus',
    Layer.outputs: 'Saídas',
  };

  @override
  Widget build(BuildContext context) {
    final s = e.sys;
    String label(Layer l) {
      if (l == Layer.inputs1 && s != null && s.maxInputs <= 32) return '1-${s.maxInputs}';
      if (l == Layer.inputs2 && s != null) return '33-${s.maxInputs}';
      return _labels[l]!;
    }

    return SizedBox(
      width: 80,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(7, 10, 7, 10),
        children: [
          for (final l in Layer.values)
            if (e.layerAvailable(l))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Btn(
                  label: label(l),
                  on: e.layer == l,
                  height: 38,
                  fontSize: 11.5,
                  onTap: e.online ? () => e.setLayer(l) : null,
                ),
              ),
        ],
      ),
    );
  }
}

// ======================================================================== barra de cima

class _TopBar extends StatelessWidget {
  final Engine e;
  final bool fine;
  final DisplayMode display;
  final VoidCallback onFine, onDisplay;
  const _TopBar(
      {required this.e, required this.fine, required this.display, required this.onFine, required this.onDisplay});

  @override
  Widget build(BuildContext context) {
    final online = e.online;
    final status = switch (e.state) {
      ConnState.online when !e.consoleOnline => 'Mesa desligada do servidor',
      ConnState.online => [e.sys?.label, e.sys?.consoleName].whereType<String>().where((x) => x.isNotEmpty).join(', '),
      ConnState.connecting => 'Conectando...',
      ConnState.offline => 'Offline',
    };
    final dotColor = !online ? C.dim : (e.consoleOnline ? C.accent : C.warn);
    final isSend = e.mode == FaderMode.sof || e.mode == FaderMode.mof;
    return SizedBox(
      height: 54,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: online ? () => showPickMix(context) : null,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      if (isSend) ...[
                        const Icon(Icons.headphones_outlined, size: 16, color: C.text),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(e.modeLabel,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: t(17, w: FontWeight.w600)),
                      ),
                      const SizedBox(width: 4),
                      if (online) const Icon(Icons.expand_more, size: 18, color: C.muted),
                    ]),
                    const SizedBox(height: 2),
                    Row(children: [
                      Dot(dotColor),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(status,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: t(11.5, c: C.muted)),
                      ),
                    ]),
                  ],
                ),
              ),
            ),
            if (!online)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Btn(
                    label: e.state == ConnState.connecting ? 'Conectando...' : 'Reconectar',
                    primary: true,
                    onTap: e.state == ConnState.offline ? () => e.connect() : null),
              ),
            const SizedBox(width: 8),
            Btn(label: 'Mix', icon: Icons.headphones_outlined, onTap: online ? () => showPickMix(context) : null),
            const SizedBox(width: 6),
            Btn(label: 'Mute', icon: Icons.volume_off_outlined, onTap: online ? () => showMuteMaster(context) : null),
            const SizedBox(width: 6),
            Btn(label: 'Fino', on: fine, onTap: onFine),
            const SizedBox(width: 6),
            Btn(
              icon: switch (display) {
                DisplayMode.normal => Icons.view_column_outlined,
                DisplayMode.faderOnly => Icons.height,
                DisplayMode.buttons => Icons.grid_view,
              },
              width: 38,
              onTap: onDisplay,
            ),
            const SizedBox(width: 6),
            Btn(icon: Icons.more_horiz, width: 38, onTap: () => showTools(context)),
          ],
        ),
      ),
    );
  }
}

Future<void> showTools(BuildContext context) {
  final e = EngineScope.read(context);
  return showSheet(context, (ctx) {
    Widget row(IconData icon, String title, String sub, VoidCallback? onTap) => ListTile(
          enabled: onTap != null,
          leading: Icon(icon, size: 20, color: onTap != null ? C.text : C.dim),
          title: Text(title, style: t(15, w: FontWeight.w600, c: onTap != null ? C.text : C.dim)),
          subtitle: Text(sub, style: t(12, c: C.muted)),
          onTap: onTap == null
              ? null
              : () {
                  Navigator.pop(ctx);
                  onTap();
                },
        );
    final a = e.access;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 12),
      children: [
        const SheetHeader('Ferramentas'),
        row(Icons.graphic_eq, 'GEQ e racks', 'Equalizador gráfico de 31 bandas',
            e.online && (a?.rack ?? true) ? () => openGeq(context) : null),
        row(Icons.output, 'Saídas', 'Atenuação, delay e fase das saídas',
            e.online && (a?.rack ?? true) ? () => e.setLayer(Layer.outputs) : null),
        row(Icons.dashboard_customize_outlined, 'Camada "Meus"', 'Escolha os canais que aparecem nela',
            e.online ? () => showCustomLayer(context) : null),
        row(Icons.tune, 'Configurações', 'Servidor, usuário, medidores e toque', () => openSetup(context)),
        row(
          e.state == ConnState.offline ? Icons.link : Icons.link_off,
          e.state == ConnState.offline ? 'Conectar' : 'Desconectar',
          e.state == ConnState.offline ? 'Ligar ao servidor da mesa' : 'Sair do servidor da mesa',
          () => e.state == ConnState.offline ? e.connect() : e.disconnect(),
        ),
      ],
    );
  });
}

// ======================================================================== faixas

class _Strips extends StatelessWidget {
  final Engine e;
  final bool fine;
  final DisplayMode display;
  const _Strips({required this.e, required this.fine, required this.display});

  @override
  Widget build(BuildContext context) {
    final list = e.faderMap;
    if (list.isEmpty) {
      return Center(
        child: StatusLine(Icons.info_outline,
            e.layer == Layer.custom ? 'Camada vazia. Escolha os canais em Ferramentas.' : 'Nada para mostrar aqui.'),
      );
    }
    final width = switch (display) {
      DisplayMode.normal => 72.0,
      DisplayMode.faderOnly => 62.0,
      DisplayMode.buttons => 84.0,
    };
    return ListView.separated(
      key: PageStorageKey('strips-${e.layer.name}'),
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(width: 4),
      itemBuilder: (ctx, i) => SizedBox(
        width: width,
        child: StripView(n: list[i], fine: fine, display: display),
      ),
    );
  }
}

class StripView extends StatelessWidget {
  final int n;
  final bool fine;
  final DisplayMode display;
  const StripView({super.key, required this.n, required this.fine, required this.display});

  @override
  Widget build(BuildContext context) {
    final e = EngineScope.of(context);
    final s = e.settings;
    final (fp, fi) = e.faderTarget(n);
    final (op, oi) = e.onTarget(n);
    final pan = e.panTarget(n);
    final level = e.value(n, fp, fi);
    final on = e.value(n, op, oi) != 0;
    final bus = e.isBusScale(n, fp);
    final cue = e.value(n, P.cue) != 0;
    final canOpen = e.typeOf(n) == ChType.input || e.typeOf(n) == ChType.stin || e.isBusMaster(n);
    final showKnob = pan != null && display != DisplayMode.faderOnly;

    Widget nameBox() => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: canOpen ? () => openChannel(context, n) : null,
          child: Container(
            height: 34,
            decoration: BoxDecoration(
              border: Border.all(color: C.line),
              borderRadius: BorderRadius.circular(7),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(e.name(n),
                    maxLines: 1, overflow: TextOverflow.clip, style: t(11.5, w: FontWeight.w600)),
                Text(_number(e, n), style: t(9, c: C.dim)),
              ],
            ),
          ),
        );

    final children = <Widget>[nameBox()];
    if (s.cueButtons && display != DisplayMode.faderOnly) {
      children.add(const SizedBox(height: 5));
      children.add(Btn(label: 'CUE', on: cue, height: 26, fontSize: 11, width: double.infinity, onTap: () => e.toggle(n, P.cue)));
    }
    if (showKnob) {
      children.add(const SizedBox(height: 6));
      children.add(Knob(
        value: e.value(n, pan.$1, pan.$2),
        min: -63,
        max: 63,
        bipolar: true,
        size: 36,
        twirl: s.twirl,
        fine: fine,
        holdMs: s.faderDelayMs,
        label: fmt.pan,
        onChanged: (v) => e.setParam(n, pan.$1, v, index: pan.$2),
      ));
    }
    children.add(const SizedBox(height: 4));
    if (display == DisplayMode.buttons) {
      children.add(Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Btn(icon: Icons.add, height: 40, width: double.infinity, onTap: () => _step(e, n, fp, fi, level, 1)),
            const SizedBox(height: 8),
            Text(fmt.faderDb(level, bus: bus), style: t(14, w: FontWeight.w700)),
            const SizedBox(height: 8),
            Btn(icon: Icons.remove, height: 40, width: double.infinity, onTap: () => _step(e, n, fp, fi, level, -1)),
          ],
        ),
      ));
    } else {
      children.add(Expanded(
        child: LevelFader(
          key: ValueKey('f$n-$fp-$fi'),
          value: level,
          bus: bus,
          fine: fine,
          snap: s.snap,
          holdMs: s.faderDelayMs,
          active: on,
          semanticLabel: e.name(n),
          meterTick: s.useMeters ? e.meterTick : null,
          meter: () => e.meter(n),
          onChanged: (v) => e.setParam(n, fp, v, index: fi),
        ),
      ));
      children.add(Text(fmt.faderDb(level, bus: bus), style: t(11, w: FontWeight.w600, c: C.muted)));
    }
    children.add(const SizedBox(height: 4));
    children.add(Btn(label: 'ON', on: on, accent: true, height: 30, fontSize: 12, width: double.infinity, onTap: () => e.toggle(n, op, index: oi)));
    return Column(children: children);
  }

  static String _number(Engine e, int n) {
    final c = e.ch[n];
    switch (c.type) {
      case ChType.input:
        return '${c.sub + 1}';
      case ChType.stin:
        return 'ST${c.sub ~/ 2 + 1}${c.sub.isEven ? 'L' : 'R'}';
      case ChType.mix:
        return 'MIX ${c.sub + 1}';
      case ChType.matrix:
        return 'MTX ${c.sub + 1}';
      case ChType.stereo:
        return 'MAIN';
      default:
        return '${n + 1}';
    }
  }

  /// Botões + e -: sobe ou desce cerca de 1 dB (0,25 dB no modo fino).
  void _step(Engine e, int n, int param, int? index, int cur, int dir) {
    final target = fmt.faderPos(cur) + dir * (fine ? 3 : 12);
    var v = fmt.faderValueAt(target.clamp(0, 1023));
    if (v == cur) v = (cur + dir).clamp(0, 1023);
    e.setParam(n, param, v, index: index);
  }
}
