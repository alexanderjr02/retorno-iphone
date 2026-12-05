import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'engine/engine.dart';
import 'engine/settings.dart';
import 'ui/home.dart';
import 'ui/scope.dart';
import 'ui/theme.dart';

/// Guarda as configuracoes no aparelho (UserDefaults no iPhone).
class PrefsStore implements SettingsStore {
  final SharedPreferencesAsync _p = SharedPreferencesAsync();
  static const keys = {
    'ServerHost', 'ServerPort', 'UserName', 'Password', 'KeepScreenOn', 'CueButtons',
    'UseMeters', 'FollowCh', 'TwirlMode', 'FaderDelay', 'SnapMode', 'CustomLayer',
    'LastMix', 'LastWasMatrix',
  };

  @override
  Future<Map<String, Object>> load() async {
    try {
      final all = await _p.getAll(allowList: keys);
      return {for (final e in all.entries) if (e.value != null) e.key: e.value!};
    } catch (_) {
      return {};
    }
  }

  @override
  Future<void> save(Map<String, Object> values) async {
    for (final e in values.entries) {
      final v = e.value;
      if (v is String) await _p.setString(e.key, v);
      if (v is bool) await _p.setBool(e.key, v);
      if (v is int) await _p.setInt(e.key, v);
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  final engine = Engine(store: PrefsStore());
  await engine.init();
  runApp(RetornoApp(engine: engine));
}

class RetornoApp extends StatefulWidget {
  final Engine engine;
  const RetornoApp({super.key, required this.engine});
  @override
  State<RetornoApp> createState() => _RetornoAppState();
}

class _RetornoAppState extends State<RetornoApp> with WidgetsBindingObserver {
  bool? _awake;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.engine.addListener(_applyWake);
    _applyWake();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.engine.removeListener(_applyWake);
    super.dispose();
  }

  void _applyWake() {
    final want = widget.engine.settings.keepAwake;
    if (want == _awake) return;
    _awake = want;
    WakelockPlus.toggle(enable: want).catchError((_) {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final e = widget.engine;
    // Ao voltar para o app, reconecta se a conexão caiu enquanto estava fora.
    if (state == AppLifecycleState.resumed && e.autoConnect && !e.online) {
      e.connect();
    }
  }

  @override
  Widget build(BuildContext context) {
    return EngineScope(
      engine: widget.engine,
      child: MaterialApp(
        title: 'Retorno',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const HomeScreen(),
      ),
    );
  }
}
