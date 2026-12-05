// Configurações (ActivitySetup): servidor, usuário, opcoes de toque.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../engine/model.dart';
import '../engine/settings.dart';
import 'scope.dart';
import 'theme.dart';

void openSetup(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SetupScreen()));
}

class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});
  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  late final TextEditingController host, port, user, pass;
  late Settings s;
  bool showPass = false;

  @override
  void initState() {
    super.initState();
    final e = EngineScope.read(context);
    s = Settings.fromMap(e.settings.toMap());
    host = TextEditingController(text: s.host);
    port = TextEditingController(text: '${s.port}');
    user = TextEditingController(text: s.user);
    pass = TextEditingController(text: s.password);
  }

  @override
  void dispose() {
    for (final c in [host, port, user, pass]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save({bool connect = false}) async {
    final e = EngineScope.read(context);
    final changedServer = s.host != host.text.trim() ||
        s.port != (int.tryParse(port.text.trim()) ?? 12301) ||
        s.user != user.text.trim() ||
        s.password != pass.text;
    s
      ..host = host.text.trim()
      ..port = int.tryParse(port.text.trim()) ?? 12301
      ..user = user.text.trim()
      ..password = pass.text;
    final wasMeters = e.settings.useMeters;
    final old = e.settings;
    s
      ..customLayer = old.customLayer
      ..lastMix = changedServer ? -1 : old.lastMix
      ..lastWasMatrix = changedServer ? false : old.lastWasMatrix;
    e.settings = s;
    await e.saveSettings();
    if (wasMeters != s.useMeters) e.setMeters(s.useMeters);
    if (!mounted) return;
    Navigator.pop(context);
    if (changedServer && e.state != ConnState.offline) {
      await e.disconnect();
      e.connect();
    } else if (connect && e.state == ConnState.offline) {
      e.connect();
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = EngineScope.of(context);
    Widget field(String label, TextEditingController c,
            {String? hint, TextInputType? type, bool obscure = false, Widget? suffix}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: TextField(
            controller: c,
            keyboardType: type,
            obscureText: obscure,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.none,
            style: t(15),
            decoration: InputDecoration(labelText: label, hintText: hint, suffixIcon: suffix),
          ),
        );
    Widget sw(String title, String sub, bool v, ValueChanged<bool> onChanged) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: t(14, w: FontWeight.w600)),
                Text(sub, style: t(12, c: C.muted)),
              ]),
            ),
            Switch(value: v, onChanged: (x) => setState(() => onChanged(x))),
          ]),
        );
    Widget seg<T>(String title, String sub, List<(T, String)> opts, T cur, ValueChanged<T> onPick) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: t(14, w: FontWeight.w600)),
            Text(sub, style: t(12, c: C.muted)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final (v, label) in opts)
                Btn(label: label, on: v == cur, height: 32, onTap: () => setState(() => onPick(v))),
            ]),
          ]),
        );

    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          SizedBox(
            height: 54,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                Btn(icon: Icons.close, width: 38, onTap: () => Navigator.pop(context)),
                const SizedBox(width: 12),
                Text('Configurações', style: t(17, w: FontWeight.w600)),
                const Spacer(),
                if (e.state == ConnState.offline) ...[
                  Btn(label: 'Salvar', onTap: () => _save()),
                  const SizedBox(width: 6),
                  Btn(label: 'Salvar e conectar', primary: true, onTap: () => _save(connect: true)),
                ] else
                  Btn(label: 'Salvar', primary: true, onTap: () => _save()),
              ]),
            ),
          ),
          const Divider(height: 1, color: C.line),
          Expanded(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  Text('Servidor da mesa', style: t(12, c: C.muted, w: FontWeight.w600)),
                  const SizedBox(height: 10),
                  field('IP do PC da mesa', host, hint: '192.168.0.10, ou demo', type: TextInputType.url),
                  field('Porta', port, hint: '12301', type: TextInputType.number),
                  field('Usuário', user),
                  field('Senha', pass,
                      obscure: !showPass,
                      suffix: IconButton(
                        icon: Icon(showPass ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                            size: 18, color: C.muted),
                        onPressed: () => setState(() => showPass = !showPass),
                      )),
                  const StatusLine(Icons.info_outline,
                      'Use os mesmos dados do app Android. "demo" abre uma mesa de teste.'),
                  if (e.lastError.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text('Último erro de conexão', style: t(12, c: C.muted, w: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Row(children: [
                      Expanded(child: Text(e.lastError, style: t(13, c: C.warn))),
                      Btn(
                        icon: Icons.copy,
                        width: 36,
                        onTap: () => Clipboard.setData(ClipboardData(text: e.lastError)),
                      ),
                    ]),
                  ],
                ]),
              ),
              const VerticalDivider(width: 1, color: C.line),
              Expanded(
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  Text('Uso', style: t(12, c: C.muted, w: FontWeight.w600)),
                  sw('Manter a tela acesa', 'A tela não apaga enquanto o app está aberto.', s.keepAwake,
                      (v) => s.keepAwake = v),
                  sw('Botões CUE', 'Mostra o CUE em cada canal.', s.cueButtons, (v) => s.cueButtons = v),
                  sw('Medidores', 'Mostra o nível de sinal de cada canal.', s.useMeters, (v) => s.useMeters = v),
                  sw('Seguir canal na mesa', 'Ao abrir um canal aqui, ele é selecionado na mesa.', s.followCh,
                      (v) => s.followCh = v),
                  sw('Knob girando', 'Desligado: o knob responde a arrastar para cima e para baixo.', s.twirl,
                      (v) => s.twirl = v),
                  seg<SnapMode>(
                    'Toque no fader',
                    'Como o fader reage quando você encosta nele.',
                    const [
                      (SnapMode.maybe, 'Só pela capa'),
                      (SnapMode.never, 'Arrastar de qualquer lugar'),
                      (SnapMode.always, 'Pula para o dedo'),
                      (SnapMode.lock, 'Travado'),
                    ],
                    s.snap,
                    (v) => s.snap = v,
                  ),
                  seg<int>(
                    'Atraso do fader',
                    'Tempo que o fader ignora a mesa depois de você soltar.',
                    [for (final ms in Settings.faderDelayOptions) (ms, ms == 0 ? 'Nenhum' : '$ms ms')],
                    s.faderDelayMs,
                    (v) => s.faderDelayMs = v,
                  ),
                ]),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
