// Escolha de mix (DialogPickMix), Mute Master e camada personalizada.
import 'package:flutter/material.dart';

import '../engine/model.dart';
import '../proto/faderspeak.dart';
import 'scope.dart';
import 'theme.dart';

Future<void> showPickMix(BuildContext context, {bool forced = false}) {
  return showSheet(context, (ctx) => _PickMix(forced: forced), dismissible: !forced);
}

class _PickMix extends StatelessWidget {
  final bool forced;
  const _PickMix({required this.forced});

  @override
  Widget build(BuildContext context) {
    final e = EngineScope.of(context);
    final s = e.sys;
    final a = e.access;
    if (s == null) return const SizedBox(height: 120);
    void pick(int i, {bool matrix = false}) {
      e.pickMix(i, matrix: matrix);
      Navigator.pop(context);
    }

    Widget tile(String top, String name, bool selected, bool allowed, VoidCallback onTap) => SizedBox(
          width: 118,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: allowed ? onTap : null,
            child: Container(
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: selected ? C.text : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: selected ? C.text : C.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(top,
                      style: t(10, w: FontWeight.w600, c: selected ? C.bg.withValues(alpha: 0.6) : C.dim, ls: 0.3)),
                  const SizedBox(height: 2),
                  Row(children: [
                    Flexible(
                      child: Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t(14, w: FontWeight.w600, c: selected ? C.bg : (allowed ? C.text : C.dim))),
                    ),
                    if (!allowed) ...[
                      const SizedBox(width: 4),
                      const Icon(Icons.lock_outline, size: 12, color: C.dim),
                    ],
                  ]),
                ],
              ),
            ),
          ),
        );

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SheetHeader(
            'Qual mix você quer controlar?',
            subtitle: forced
                ? 'Seu usuário não controla a mix principal. Escolha o seu retorno.'
                : 'Os faders passam a mexer no envio para a mix escolhida.',
            trailing: forced
                ? null
                : Btn(icon: Icons.close, width: 36, onTap: () => Navigator.pop(context)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (a == null || a.mainMix)
                  tile('MAIN', 'Mix principal', e.mode == FaderMode.foh, true, () => pick(-1)),
                for (int i = 0; i < s.maxMix; i++)
                  tile('MIX ${i + 1}', e.busName(i), e.mode == FaderMode.sof && e.activeMix == i,
                      a == null || a.mix(i), () => pick(i)),
              ],
            ),
          ),
          if (s.maxMatrix > 0 && (a == null || a.anyMatrix || a.masters)) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Text('Matrizes', style: t(12, c: C.muted, w: FontWeight.w600)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (int i = 0; i < s.maxMatrix; i++)
                    tile('MTX ${i + 1}', e.matrixName(i), e.mode == FaderMode.mof && e.activeMatrix == i,
                        a == null || a.matrix(i), () => pick(i, matrix: true)),
                ],
              ),
            ),
          ],
          if (forced) ...[
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: GestureDetector(
                onTap: () {
                  Navigator.pop(context);
                  e.disconnect();
                },
                child: Text('Desconectar', style: t(13, c: C.muted)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

Future<void> showMuteMaster(BuildContext context) {
  EngineScope.read(context).syncMuteMaster();
  return showSheet(context, (ctx) {
    final e = EngineScope.of(ctx);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SheetHeader('Mute Master',
            subtitle: 'Liga e desliga os grupos de mute da mesa.',
            trailing: Btn(icon: Icons.close, width: 36, onTap: () => Navigator.pop(ctx))),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Row(
            children: [
              for (int i = 0; i < 8; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Btn(
                    label: '${i + 1}',
                    on: e.muteMaster[i],
                    height: 64,
                    fontSize: 18,
                    onTap: () => e.toggleMuteMaster(i),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  });
}

Future<void> showCustomLayer(BuildContext context) {
  return showSheet(context, (ctx) => const _CustomLayer());
}

class _CustomLayer extends StatefulWidget {
  const _CustomLayer();
  @override
  State<_CustomLayer> createState() => _CustomLayerState();
}

class _CustomLayerState extends State<_CustomLayer> {
  late List<int> sel;

  @override
  void initState() {
    super.initState();
    sel = [...EngineScope.read(context).settings.customLayer];
  }

  @override
  Widget build(BuildContext context) {
    final e = EngineScope.of(context);
    final s = e.sys;
    if (s == null) return const SizedBox(height: 120);
    final all = <int>[
      for (int i = 0; i < s.maxInputs; i++) s.offInput + i,
      for (int i = 0; i < s.maxStin; i++) s.offStin + i,
      for (int i = 0; i < s.maxMix; i++) s.offMix + i,
      for (int i = 0; i < s.maxMatrix; i++) s.offMatrix + i,
      for (int i = 0; i < 3; i++) s.offStereo + i,
    ].where(e.canAccessChannel).toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SheetHeader(
          'Camada "Meus"',
          subtitle: 'Toque nos canais na ordem em que quer ver. ${sel.length} escolhidos.',
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            Btn(label: 'Limpar', onTap: sel.isEmpty ? null : () => setState(sel.clear)),
            const SizedBox(width: 8),
            Btn(
              label: 'Salvar',
              primary: true,
              onTap: () {
                e.setCustomLayer(sel);
                e.setLayer(Layer.custom);
                Navigator.pop(context);
              },
            ),
          ]),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final n in all)
                  _ChannelChip(
                    name: e.name(n),
                    order: sel.indexOf(n),
                    bus: e.typeOf(n) != ChType.input && e.typeOf(n) != ChType.stin,
                    onTap: () => setState(() => sel.contains(n) ? sel.remove(n) : sel.add(n)),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ChannelChip extends StatelessWidget {
  final String name;
  final int order;
  final bool bus;
  final VoidCallback onTap;
  const _ChannelChip({required this.name, required this.order, required this.bus, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final on = order >= 0;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 84,
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: on ? C.text : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: on ? C.text : C.line),
        ),
        child: Row(children: [
          Expanded(
            child: Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t(12, w: FontWeight.w600, c: on ? C.bg : (bus ? C.muted : C.text))),
          ),
          if (on) Text('${order + 1}', style: t(11, w: FontWeight.w700, c: C.bg)),
        ]),
      ),
    );
  }
}
