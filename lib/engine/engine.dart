// Motor do app: conexão, login, estado da mesa e o que enviar em cada modo.
// Segue o comportamento de Global, TCPClient e ActivityFaders do APK 3.1.1.
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../net/md5.dart';
import '../net/transport.dart';
import '../proto/faderspeak.dart';
import '../proto/pb.dart';
import 'model.dart';
import 'settings.dart';

typedef TransportFactory = Transport Function(String host);

class Engine extends ChangeNotifier {
  Engine({SettingsStore? store, TransportFactory? transportFactory})
      : _store = store ?? MemoryStore(),
        _factory = transportFactory ?? createTransport;

  final SettingsStore _store;
  final TransportFactory _factory;
  Settings settings = Settings();

  // ---- conexão
  Transport? _t;
  StreamSubscription<List<int>>? _sub;
  FrameReader _reader = FrameReader();
  ConnState state = ConnState.offline;
  bool authorized = false;
  bool consoleOnline = true;
  int session = 0;
  String lastError = '';
  bool autoConnect = false;
  bool _closing = false;
  bool _startedSession = false;

  // ---- dados da mesa
  SysInfo? sys;
  Access? access;
  List<Channel> ch = [];
  final List<bool> muteMaster = List.filled(8, false);
  final Map<int, GeqRack> geq = {};
  final Map<int, RackSlot> racks = {};
  final List<OutPort> outputs = [];
  int selChannel = -1;

  // ---- o que ja foi sincronizado
  final List<bool> mixSynced = List.filled(16, false);
  final List<bool> matrixSynced = List.filled(8, false);
  bool mainSynced = false, muteSynced = false, outportSynced = false;

  // ---- tela principal
  Layer layer = Layer.inputs1;
  FaderMode mode = FaderMode.foh;
  int activeMix = 0;
  int activeMatrix = 0;
  List<int> faderMap = [];

  /// A tela deve abrir a escolha de mix (sem poder cancelar).
  bool needPickMix = false;

  /// Medidores mudam muito: ficam num notificador separado.
  final ValueNotifier<int> meterTick = ValueNotifier(0);
  int _lastMeter = 0;
  Timer? _meterReset;

  /// Avisos curtos para a tela (mensagens do servidor, erros).
  final StreamController<String> _notices = StreamController.broadcast();
  Stream<String> get notices => _notices.stream;

  bool get online => state == ConnState.online && authorized && sys != null;

  Future<void> init() async {
    settings = Settings.fromMap(await _store.load());
    notifyListeners();
  }

  Future<void> saveSettings() async {
    await _store.save(settings.toMap());
    notifyListeners();
  }

  // ================================================================ conexão

  Future<void> connect() async {
    if (state != ConnState.offline) return;
    final host = settings.host.trim();
    if (host.isEmpty) {
      _fail('Nenhum servidor configurado.');
      return;
    }
    state = ConnState.connecting;
    lastError = '';
    notifyListeners();
    _reader = FrameReader();
    session = 0;
    _startedSession = false;
    final t = _factory(host);
    _t = t;
    try {
      await t.connect(host, settings.port);
    } on TransportError catch (e) {
      if (_t == t) _t = null;
      state = ConnState.offline;
      _fail(e.message);
      return;
    } catch (e) {
      if (_t == t) _t = null;
      state = ConnState.offline;
      _fail('Não consegui conectar: $e');
      return;
    }
    if (_t != t) {
      await t.close();
      return; // cancelado no meio
    }
    _closing = false;
    _sub = t.incoming.listen(_onData, onDone: _onClosed, onError: (_) => _onClosed());
    state = ConnState.online;
    notifyListeners();
    _login();
  }

  void _login() {
    _send(baseMsg(
      sessionId: session,
      userName: settings.user,
      passHash: md5Hex(settings.password),
      version: kProtocolVersion,
      command: commandMsg(Cmd.getSys),
    ));
  }

  Future<void> disconnect() async {
    autoConnect = false;
    if (_t != null && state == ConnState.online) {
      _send(baseMsg(sessionId: session, command: commandMsg(Cmd.goodbye)));
    }
    await _close();
  }

  Future<void> _close([String? reason]) async {
    _closing = true;
    final t = _t;
    _t = null;
    final sub = _sub;
    _sub = null;
    _resetAfterDisconnect();
    if (reason != null) {
      lastError = reason;
      _notices.add(reason);
    }
    notifyListeners();
    await sub?.cancel();
    await t?.close();
  }

  void _onClosed() {
    if (_closing) return;
    _close('A conexão com o servidor caiu.');
  }

  void _resetAfterDisconnect() {
    state = ConnState.offline;
    authorized = false;
    _startedSession = false;
    _meterReset?.cancel();
    _meterReset = null;
    _resetSync();
    for (final c in ch) {
      c.meters.clear();
    }
    meterTick.value++;
  }

  void _resetSync() {
    mainSynced = muteSynced = outportSynced = false;
    mixSynced.fillRange(0, mixSynced.length, false);
    matrixSynced.fillRange(0, matrixSynced.length, false);
    for (final c in ch) {
      c.synced = false;
    }
    for (final g in geq.values) {
      g.synced = false;
    }
  }

  void _fail(String msg) {
    lastError = msg;
    _notices.add(msg);
    notifyListeners();
  }

  void _send(Uint8List msg) => _t?.send(frame(msg));

  void _sendCommand(int cmd, {int param = P.none, int? lo, int? hi}) {
    _send(baseMsg(sessionId: session, command: commandMsg(cmd, param: param, lo: lo, hi: hi)));
  }

  // ================================================================ recebimento

  void _onData(List<int> chunk) {
    List<Uint8List> msgs;
    try {
      msgs = _reader.add(chunk);
    } on FormatException {
      _close('Resposta inválida do servidor.');
      return;
    }
    var changed = false;
    for (final m in msgs) {
      if (_t == null) break;
      try {
        changed |= _handle(PbMsg.parse(m));
      } on FormatException {
        // O app Android so registra e segue em frente.
      }
    }
    if (changed) notifyListeners();
  }

  bool _handle(PbMsg m) {
    final sid = m.uint(F.sessionId);
    if (sid != null) session = sid;
    var changed = false;

    final gm = m.message(F.genMessage);
    if (gm != null) {
      changed = true;
      final type = gm.int32(1) ?? 0;
      final text = gm.string(2);
      switch (type) {
        case Msg.auth:
          final v = double.tryParse(m.string(F.version) ?? '');
          if (v == null || v < 20151123) {
            _close('Este servidor é antigo demais para este app. Atualize o programa no PC.');
            return true;
          }
          final ur = m.message(F.userRecord);
          if (ur != null) access = _parseAccess(ur);
          authorized = true;
          autoConnect = true;
          if (text != null && text.isNotEmpty) _notices.add(text);
          break;
        case Msg.denied:
          _close(text?.isNotEmpty == true ? text! : 'Acesso negado pelo servidor.');
          return true;
        case Msg.consoleOnline:
          consoleOnline = true;
          break;
        case Msg.consoleOffline:
          consoleOnline = false;
          break;
        default:
          if (text != null && text.isNotEmpty) _notices.add(text);
      }
    } else {
      final ur = m.message(F.userRecord);
      if (ur != null) {
        access = _parseAccess(ur);
        changed = true;
      }
    }

    final ss = m.message(F.sysStatus);
    if (ss != null) {
      _applySys(ss);
      changed = true;
    }
    final bs = m.message(F.busSync);
    if (bs != null) {
      _applyBusSync(bs);
      changed = true;
    }
    final gp = m.message(F.generalParam);
    if (gp != null) {
      _applyGeneral(gp);
      changed = true;
    }
    final cs = m.message(F.channelSync);
    if (cs != null) {
      _applyChannelSync(cs);
      changed = true;
    }
    final gs = m.message(F.geqSync);
    if (gs != null) {
      _applyGeqSync(gs);
      changed = true;
    }
    final gsp = m.message(F.geqSetParam);
    if (gsp != null) {
      _applyGeqParam(gsp);
      changed = true;
    }
    final rs = m.message(F.rackSync);
    if (rs != null) {
      final slot = rs.int32(1) ?? 0;
      final r = racks[slot] ??= RackSlot();
      r.type = rs.int32(2) ?? r.type;
      r.source = rs.int32(3) ?? r.source;
      changed = true;
    }
    final cp = m.message(F.channelParam);
    if (cp != null) changed |= _applyChannelParam(cp);

    if (authorized && sys != null && access != null && !_startedSession) {
      _afterLogin();
    }
    return changed;
  }

  Access _parseAccess(PbMsg u) => Access(
        active: u.boolean(4) ?? true,
        channel: u.boolean(5) ?? false,
        mainMix: u.boolean(6) ?? false,
        mixes: u.bools(7),
        matrices: u.bools(8),
        channels: u.bools(9),
        masters: u.boolean(10) ?? false,
        rack: u.boolean(11) ?? false,
      );

  void _applySys(PbMsg s) {
    final info = SysInfo(
      consoleType: s.int32(1) ?? 4,
      offInput: s.int32(10) ?? 0,
      offStin: s.int32(11) ?? 0,
      offMix: s.int32(12) ?? 0,
      offMatrix: s.int32(13) ?? 0,
      offStereo: s.int32(14) ?? 0,
      offMonitor: s.int32(15) ?? 0,
      maxInputs: s.int32(16) ?? 0,
      maxStin: s.int32(17) ?? 0,
      maxMix: (s.int32(18) ?? 0).clamp(0, 16),
      maxMatrix: (s.int32(19) ?? 0).clamp(0, 8),
      label: s.string(32) ?? '',
    );
    final old = sys;
    final rebuild = old == null ||
        old.totalChannels != info.totalChannels ||
        old.offMix != info.offMix ||
        old.offStin != info.offStin ||
        old.offMatrix != info.offMatrix ||
        old.offStereo != info.offStereo;
    sys = info;
    if (rebuild) _buildChannels(info);
    _makeFaderMap();
  }

  void _buildChannels(SysInfo s) {
    final n = s.totalChannels;
    String two(int i) => (i + 1).toString().padLeft(2);
    final list = <Channel>[for (int i = 0; i < n; i++) Channel('Ch${two(i)}', ChType.none, i)];
    for (int i = 0; i < s.maxInputs && s.offInput + i < n; i++) {
      list[s.offInput + i]
        ..name = 'Ch${two(i)}'
        ..type = ChType.input
        ..sub = i;
    }
    for (int i = 0; i < s.maxStin && s.offStin + i < n; i++) {
      list[s.offStin + i]
        ..name = 'StIn${i ~/ 2 + 1}${i.isEven ? 'L' : 'R'}'
        ..type = ChType.stin
        ..sub = i;
    }
    for (int i = 0; i < s.maxMix && s.offMix + i < n; i++) {
      list[s.offMix + i]
        ..name = 'Mx${two(i)}'
        ..type = ChType.mix
        ..sub = i;
    }
    for (int i = 0; i < s.maxMatrix && s.offMatrix + i < n; i++) {
      list[s.offMatrix + i]
        ..name = 'Mt${two(i)}'
        ..type = ChType.matrix
        ..sub = i;
    }
    const st = ['ST L', 'ST R', 'Mono'];
    for (int i = 0; i < 3 && s.offStereo + i < n; i++) {
      list[s.offStereo + i]
        ..name = st[i]
        ..type = ChType.stereo
        ..sub = i;
    }
    if (s.offMonitor < n && s.offMonitor >= s.offStereo + 3) {
      list[s.offMonitor]
        ..name = 'Monitor'
        ..type = ChType.monitor
        ..sub = 0;
    }
    ch = list;
  }

  void _applyBusSync(PbMsg b) {
    final s = sys;
    if (s == null) return;
    final bus = b.int32(1) ?? 0;
    final start = b.int32(2) ?? 0;
    final types = b.int32s(3);
    final on = b.int32s(4);
    final pos = b.int32s(5);
    final cue = b.int32s(6);
    final level = b.int32s(7);
    final pan = b.int32s(8);
    final names = b.strings(10);
    final pair = b.int32s(12);
    final panLink = b.int32s(13);
    final busType = b.int32s(14);
    int at(List<int> l, int i) => i < l.length ? l[i] : 0;
    final isMatrix = s.maxMatrix > 0 && bus >= s.offMatrix && bus < s.offMatrix + s.maxMatrix;
    final isMix = !isMatrix && bus >= s.offMix && bus < s.offMix + s.maxMix;
    final count = [types.length, on.length, level.length, names.length].reduce((a, b) => a > b ? a : b);
    for (int i = 0; i < count; i++) {
      final c = start + i;
      if (c < 0 || c >= ch.length) continue;
      final x = ch[c];
      if (i < types.length) x.p[P.type] = types[i];
      if (i < pair.length) x.p[P.pair] = pair[i];
      if (i < panLink.length) x.p[P.panLink] = panLink[i];
      if (i < busType.length) x.p[P.busType] = busType[i];
      if (i < cue.length) x.p[P.cue] = cue[i];
      if (i < names.length) x.name = names[i];
      if (bus == s.offStereo) {
        x.p[P.on] = at(on, i);
        x.p[P.fader] = at(level, i);
      } else if (isMatrix) {
        final k = bus - s.offMatrix;
        (x.ix[P.sendToMatrixOn] ??= {})[k] = at(on, i);
        (x.ix[P.sendToMatrix] ??= {})[k] = at(level, i);
        (x.ix[P.sendToMatrixPan] ??= {})[k] = at(pan, i);
        (x.ix[P.sendToMatrixPre] ??= {})[k] = at(pos, i);
      } else if (isMix) {
        final k = bus - s.offMix;
        (x.ix[P.sendToMixOn] ??= {})[k] = at(on, i);
        (x.ix[P.sendToMix] ??= {})[k] = at(level, i);
        (x.ix[P.sendToMixPan] ??= {})[k] = at(pan, i);
        (x.ix[P.sendToMixPre] ??= {})[k] = at(pos, i);
      }
    }
    if (bus == s.offStereo) {
      mainSynced = true;
    } else if (isMatrix) {
      matrixSynced[bus - s.offMatrix] = true;
    } else if (isMix) {
      mixSynced[bus - s.offMix] = true;
    }
  }

  void _applyChannelSync(PbMsg c) {
    final n = c.int32(1) ?? -1;
    if (n < 0 || n >= ch.length) return;
    final x = ch[n];
    for (final f in c.fields.keys) {
      if (f == 1) continue;
      if (f == 11) {
        x.name = c.string(11) ?? x.name;
        continue;
      }
      if (f == 80) {
        x.hardName = c.string(80) ?? '';
        continue;
      }
      final map = channelSyncField(f);
      if (map == null) continue;
      final (param, idx) = map;
      if (idx == -1) {
        final vals = c.int32s(f);
        final m = x.ix[param] ??= {};
        for (int i = 0; i < vals.length; i++) {
          m[i] = vals[i];
        }
      } else if (idx != null) {
        (x.ix[param] ??= {})[idx] = c.int32(f) ?? 0;
      } else {
        x.p[param] = c.int32(f) ?? 0;
      }
    }
    x.synced = true;
  }

  bool _applyChannelParam(PbMsg c) {
    final param = c.int32(1) ?? 0;
    final base = c.int32(3) ?? 0;
    final index = c.int32(4);
    final vals = c.int32s(5);
    final strs = c.strings(16);

    if (param == P.none) {
      // Re-sync pedido pelo servidor: esquece tudo e pede de novo.
      _resetSync();
      _syncForMode();
      return true;
    }
    if (P.meters.contains(param)) {
      for (int k = 0; k < vals.length; k++) {
        final n = base + k;
        if (n >= 0 && n < ch.length) ch[n].meters[param] = vals[k];
      }
      _lastMeter = DateTime.now().millisecondsSinceEpoch;
      meterTick.value++;
      return false;
    }
    if (param == P.name || param == P.hardName) {
      for (int k = 0; k < strs.length; k++) {
        final n = base + k;
        if (n < 0 || n >= ch.length) continue;
        if (param == P.name) {
          ch[n].name = strs[k];
        } else {
          ch[n].hardName = strs[k];
        }
      }
      return true;
    }
    for (int k = 0; k < vals.length; k++) {
      final n = base + k;
      if (n < 0 || n >= ch.length) continue;
      if (index != null && P.indexed.contains(param)) {
        (ch[n].ix[param] ??= {})[index] = vals[k];
      } else {
        ch[n].p[param] = vals[k];
      }
    }
    return true;
  }

  void _applyGeneral(PbMsg g) {
    final param = g.int32(1) ?? 0;
    final index = g.int32(2) ?? 0;
    final vals = g.int32s(6);
    final strs = g.strings(7);
    switch (param) {
      case Gen.muteMaster:
        for (int k = 0; k < vals.length; k++) {
          final i = index + k;
          if (i >= 0 && i < 8) muteMaster[i] = vals[k] != 0;
        }
        muteSynced = true;
        break;
      case Gen.selChannel:
        if (vals.isNotEmpty) selChannel = vals.first;
        break;
      case Gen.outCount:
        if (vals.isNotEmpty) {
          final n = vals.first.clamp(0, 128);
          while (outputs.length < n) {
            outputs.add(OutPort('Out ${outputs.length + 1}'));
          }
          if (outputs.length > n) outputs.removeRange(n, outputs.length);
          outportSynced = true;
          _makeFaderMap();
        }
        break;
      case Gen.outName:
        for (int k = 0; k < strs.length; k++) {
          final i = index + k;
          if (i >= 0 && i < outputs.length) outputs[i].name = strs[k];
        }
        break;
      case Gen.outAtt:
      case Gen.outDelayOn:
      case Gen.outDelayTime:
      case Gen.outPhase:
        for (int k = 0; k < vals.length; k++) {
          final i = index + k;
          if (i < 0 || i >= outputs.length) continue;
          final o = outputs[i];
          if (param == Gen.outAtt) o.att = vals[k];
          if (param == Gen.outDelayOn) o.delayOn = vals[k];
          if (param == Gen.outDelayTime) o.delayTime = vals[k];
          if (param == Gen.outPhase) o.phase = vals[k];
        }
        break;
    }
  }

  void _applyGeqSync(PbMsg g) {
    final rack = g.int32(1) ?? 0;
    final r = geq[rack] ??= GeqRack();
    r.type = g.int32(2) ?? r.type;
    r.bandsAvail = g.int32(3) ?? r.bandsAvail;
    r.link = g.int32(4) ?? r.link;
    r.linkLR = g.int32(5) ?? r.linkLR;
    r.on = g.boolean(6) ?? r.on;
    final bands = g.int32s(7);
    for (int i = 0; i < bands.length && i < r.bands.length; i++) {
      r.bands[i] = bands[i];
    }
    r.synced = true;
  }

  void _applyGeqParam(PbMsg g) {
    final param = g.int32(1) ?? 0;
    final rack = g.int32(2) ?? 0;
    final index = g.int32(3) ?? 0;
    final vals = g.int32s(4);
    final r = geq[rack] ??= GeqRack();
    for (int k = 0; k < vals.length; k++) {
      final v = vals[k];
      switch (param) {
        case Geq.band:
          if (index + k >= 0 && index + k < r.bands.length) r.bands[index + k] = v;
          break;
        case Geq.on:
          r.on = v != 0;
          break;
        case Geq.link:
          r.link = v;
          break;
        case Geq.linkLR:
          r.linkLR = v;
          break;
        case Geq.type:
          r.type = v;
          break;
        case Geq.bandsAvail:
          r.bandsAvail = v;
          break;
      }
    }
  }

  // ================================================================ depois do login

  void _afterLogin() {
    _startedSession = true;
    _meterReset?.cancel();
    _meterReset = Timer.periodic(const Duration(milliseconds: 500), (_) => _resetMeters());
    _checkPerm(initial: true);
    if (_t == null) return;
    _syncForMode();
  }

  /// Mesmo criterio de ActivityFaders.checkPerm.
  void _checkPerm({bool initial = false}) {
    final a = access;
    final s = sys;
    if (a == null || s == null) return;
    if (!a.mainMix && !a.anyMix && !a.anyMatrix) {
      _close('Seu usuário não tem acesso a nada nesta mesa. Desconectado.');
      return;
    }
    if (initial && settings.lastMix >= 0) {
      if (!settings.lastWasMatrix && a.mix(settings.lastMix) && settings.lastMix < s.maxMix) {
        _setMode(FaderMode.sof, settings.lastMix);
      } else if (settings.lastWasMatrix &&
          a.matrix(settings.lastMix) &&
          settings.lastMix < s.maxMatrix) {
        _setMode(FaderMode.mof, settings.lastMix);
      }
    }
    switch (mode) {
      case FaderMode.foh:
        if (!a.mainMix) {
          if (a.anyMix || a.anyMatrix) needPickMix = true;
        }
        break;
      case FaderMode.master:
        if (!a.masters) _fallback(a);
        break;
      case FaderMode.outportAtt:
      case FaderMode.outportDelay:
        if (!a.rack) _fallback(a);
        break;
      case FaderMode.sof:
        if (!a.mix(activeMix) || activeMix >= s.maxMix) {
          if (a.anyMix || a.anyMatrix) {
            needPickMix = true;
          } else {
            _setMode(FaderMode.foh, 0);
          }
        }
        break;
      case FaderMode.mof:
        if (!a.matrix(activeMatrix) || activeMatrix >= s.maxMatrix) {
          if (a.anyMix || a.anyMatrix) {
            needPickMix = true;
          } else {
            _setMode(FaderMode.foh, 0);
          }
        }
        break;
    }
    _makeFaderMap();
  }

  void _fallback(Access a) {
    if (a.mainMix) {
      layer = Layer.inputs1;
      _setMode(FaderMode.foh, 0);
    } else if (a.mix(activeMix)) {
      _setMode(FaderMode.sof, activeMix);
    } else {
      final first = a.mixes.indexWhere((b) => b);
      if (first >= 0) {
        _setMode(FaderMode.sof, first);
      } else {
        needPickMix = true;
      }
    }
  }

  void _resetMeters() {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastMeter <= 500) return;
    var any = false;
    for (final c in ch) {
      if (c.meters.isEmpty) continue;
      any = true;
      c.meters.clear();
    }
    if (any) meterTick.value++;
  }

  /// O que o APK pede ao trocar de modo (setFaderMode).
  void _syncForMode() {
    final s = sys;
    if (s == null || !authorized || _t == null) return;
    switch (mode) {
      case FaderMode.sof:
        if (!mixSynced[activeMix]) {
          _sendCommand(Cmd.busSync, lo: s.offMix + activeMix);
          _sendCommand(Cmd.channelSync, lo: s.offMix + activeMix);
        }
        break;
      case FaderMode.mof:
        if (!matrixSynced[activeMatrix]) {
          _sendCommand(Cmd.busSync, lo: s.offMatrix + activeMatrix);
          _sendCommand(Cmd.channelSync, lo: s.offMatrix + activeMatrix);
        }
        break;
      case FaderMode.foh:
      case FaderMode.master:
        if (!mainSynced) _sendCommand(Cmd.busSync, lo: s.offStereo);
        break;
      case FaderMode.outportAtt:
      case FaderMode.outportDelay:
        if (!outportSynced) {
          _send(baseMsg(
              sessionId: session, generalParam: generalParamMsg(Gen.outAll, 0, request: true)));
        }
        break;
    }
    // A camada Master mostra os masters, que vem da sincronia do stereo.
    if (layer == Layer.master && !mainSynced && mode != FaderMode.foh && mode != FaderMode.master) {
      _sendCommand(Cmd.busSync, lo: s.offStereo);
    }
    if (!muteSynced) _sendCommand(Cmd.muteMasterSync);
    _sendGeneral(Gen.meters, 0, settings.useMeters ? 1 : 0);
  }

  // ================================================================ modos e camadas

  void _setMode(FaderMode m, int index) {
    mode = m;
    if (m == FaderMode.sof) activeMix = index;
    if (m == FaderMode.mof) activeMatrix = index;
    if (m == FaderMode.outportAtt || m == FaderMode.outportDelay) {
      layer = Layer.outputs;
    } else if (layer == Layer.outputs) {
      layer = Layer.inputs1;
    }
    _makeFaderMap();
  }

  /// Escolha de mix (retorno). index < 0 volta para a mix principal.
  void pickMix(int index, {bool matrix = false}) {
    needPickMix = false;
    if (index < 0) {
      _setMode(FaderMode.foh, 0);
      settings.lastMix = -1;
    } else {
      _setMode(matrix ? FaderMode.mof : FaderMode.sof, index);
      settings.lastMix = index;
      settings.lastWasMatrix = matrix;
    }
    saveSettings();
    _syncForMode();
    notifyListeners();
  }

  void showMasters() {
    final a = access;
    if (a != null && !a.masters && !a.mainMix && !a.anyMix) return;
    layer = Layer.master;
    if (mode == FaderMode.outportAtt || mode == FaderMode.outportDelay) {
      mode = (a == null || a.mainMix) ? FaderMode.foh : FaderMode.sof;
    }
    _makeFaderMap();
    _syncForMode();
    notifyListeners();
  }

  void setLayer(Layer l) {
    final a = access;
    if (l == Layer.outputs) {
      if (a != null && !a.rack) return;
      _setMode(FaderMode.outportAtt, 0);
    } else if (l == Layer.master) {
      showMasters();
      return;
    } else {
      if (mode == FaderMode.outportAtt || mode == FaderMode.outportDelay) {
        mode = (a == null || a.mainMix) ? FaderMode.foh : FaderMode.sof;
      }
      layer = l;
      _makeFaderMap();
    }
    _syncForMode();
    notifyListeners();
  }

  void setOutputMode(bool delay) {
    _setMode(delay ? FaderMode.outportDelay : FaderMode.outportAtt, 0);
    _syncForMode();
    notifyListeners();
  }

  bool layerAvailable(Layer l) {
    final s = sys;
    switch (l) {
      case Layer.inputs1:
        return true;
      case Layer.inputs2:
        return s != null && s.maxInputs > 32;
      case Layer.stin:
        return s == null || s.maxStin > 0;
      case Layer.master:
        return true;
      case Layer.custom:
        return true;
      case Layer.outputs:
        return access?.rack ?? true;
    }
  }

  /// Mesma montagem de ActivityFaders.makeFaderMap.
  void _makeFaderMap() {
    final s = sys;
    if (s == null) {
      faderMap = [];
      return;
    }
    final out = <int>[];
    switch (layer) {
      case Layer.inputs1:
      case Layer.inputs2:
        final page = layer == Layer.inputs1 ? 0 : 1;
        for (int i = page * 32; i < (page + 1) * 32 && i < s.maxInputs; i++) {
          out.add(s.offInput + i);
        }
        break;
      case Layer.stin:
        for (int i = 0; i < s.maxStin; i++) {
          out.add(s.offStin + i);
        }
        break;
      case Layer.master:
        for (int i = 0; i < s.maxMix; i++) {
          out.add(s.offMix + i);
        }
        for (int i = 0; i < s.maxMatrix; i++) {
          out.add(s.offMatrix + i);
        }
        for (int i = 0; i < 3; i++) {
          out.add(s.offStereo + i);
        }
        break;
      case Layer.custom:
        out.addAll(settings.customLayer.where((c) => c >= 0 && c < ch.length));
        break;
      case Layer.outputs:
        for (int i = 0; i < outputs.length; i++) {
          out.add(i);
        }
        break;
    }
    faderMap = layer == Layer.outputs ? out : out.where(canAccessChannel).toList();
  }

  void setCustomLayer(List<int> channels) {
    settings.customLayer = channels;
    saveSettings();
    _makeFaderMap();
    notifyListeners();
  }

  // ================================================================ permissoes

  int typeOf(int n) => (n >= 0 && n < ch.length) ? ch[n].type : ChType.none;

  /// Global.canAccessChannel: entradas livres (o servidor confere de novo),
  /// mixes, matrizes e stereo conforme o usuário.
  bool canAccessChannel(int n) {
    final a = access;
    if (a == null) return true;
    if (n < 0 || n >= ch.length) return false;
    switch (typeOf(n)) {
      case ChType.mix:
        return a.mix(ch[n].sub) || a.masters;
      case ChType.matrix:
        return a.matrix(ch[n].sub) || a.masters;
      case ChType.stereo:
        return a.mainMix || a.masters;
      default:
        return true;
    }
  }

  bool get hasMixAccess => (access?.anyMix ?? false) || (access?.anyMatrix ?? false);

  String busName(int mix) {
    final s = sys;
    if (mix < 0 || s == null) return 'Mix principal';
    final n = s.offMix + mix;
    return n >= 0 && n < ch.length ? ch[n].name.trim() : 'Mix ${mix + 1}';
  }

  String matrixName(int m) {
    final s = sys;
    if (m < 0 || s == null) return '';
    final n = s.offMatrix + m;
    return n >= 0 && n < ch.length ? ch[n].name.trim() : 'Matriz ${m + 1}';
  }

  String get modeLabel {
    switch (mode) {
      case FaderMode.foh:
        return 'Mix principal';
      case FaderMode.sof:
        return busName(activeMix);
      case FaderMode.mof:
        return matrixName(activeMatrix);
      case FaderMode.master:
        return 'Masters';
      case FaderMode.outportAtt:
        return 'Saídas, atenuação';
      case FaderMode.outportDelay:
        return 'Saídas, delay';
    }
  }

  // ================================================================ faixa de canal

  bool isBusMaster(int n) {
    final t = typeOf(n);
    return t == ChType.mix || t == ChType.matrix || t == ChType.stereo;
  }

  /// Qual parametro e indice o fader da faixa controla (ActivityFaders$5).
  (int, int?) faderTarget(int n) {
    final t = typeOf(n);
    switch (mode) {
      case FaderMode.sof:
        if (t == ChType.input || t == ChType.stin) return (P.sendToMix, activeMix);
        return (P.fader, null);
      case FaderMode.mof:
        if (t == ChType.input || t == ChType.stin) {
          return sys?.isM7cl == true ? (P.sendToMatrix, activeMatrix) : (P.fader, null);
        }
        if (t == ChType.mix || t == ChType.stereo) return (P.sendToMatrix, activeMatrix);
        return (P.fader, null);
      default:
        return (P.fader, null);
    }
  }

  /// Botao On (ActivityFaders$1).
  (int, int?) onTarget(int n) {
    final (p, _) = faderTarget(n);
    if (p == P.sendToMix) return (P.sendToMixOn, activeMix);
    if (p == P.sendToMatrix) return (P.sendToMatrixOn, activeMatrix);
    return (P.on, null);
  }

  /// Knob de pan (ActivityFaders$6).
  (int, int?)? panTarget(int n) {
    final (p, _) = faderTarget(n);
    if (p == P.sendToMix) return (P.sendToMixPan, activeMix);
    if (p == P.sendToMatrix) return (P.sendToMatrixPan, activeMatrix);
    if (mode == FaderMode.foh || mode == FaderMode.master) {
      return isBusMaster(n) && typeOf(n) == ChType.stereo ? null : (P.pan, null);
    }
    return null;
  }

  /// Fader na escala de barramento (mix/matriz/stereo) ou de canal.
  bool isBusScale(int n, int param) => param == P.fader && isBusMaster(n);

  int value(int n, int param, [int? index]) {
    if (n < 0 || n >= ch.length) return 0;
    return index == null ? ch[n].get(param) : ch[n].getIx(param, index);
  }

  int meter(int n) => meterOf(n, P.meterPre);
  int meterOf(int n, int param) =>
      (n >= 0 && n < ch.length) ? (ch[n].meters[param] ?? 0) : 0;

  String name(int n) => (n >= 0 && n < ch.length) ? ch[n].name.trim() : '';

  /// Global.setParam(send=true): limita, guarda, envia.
  void setParam(int n, int param, int v, {int? index}) {
    if (n < 0 || n >= ch.length) return;
    final val = Ranges.clamp(param, v);
    if (index == null) {
      if (ch[n].p[param] == val) return;
      ch[n].p[param] = val;
    } else {
      final m = ch[n].ix[param] ??= {};
      if (m[index] == val) return;
      m[index] = val;
    }
    _send(baseMsg(
        sessionId: session,
        channelParam: channelParamMsg(param, n, index: index, values: [val])));
    notifyListeners();
  }

  void toggle(int n, int param, {int? index}) {
    final cur = value(n, param, index);
    setParam(n, param, cur != 0 ? 0 : 1, index: index);
  }

  void setName(int n, String name) {
    if (n < 0 || n >= ch.length) return;
    final v = name.length > 8 ? name.substring(0, 8) : name;
    ch[n].name = v;
    _send(baseMsg(sessionId: session, channelParam: channelParamMsg(P.name, n, strs: [v])));
    notifyListeners();
  }

  void flattenEq(int n) {
    if (n < 0 || n >= ch.length) return;
    for (final g in [P.eq1G, P.eq2G, P.eq3G, P.eq4G]) {
      ch[n].p[g] = 0;
    }
    _send(baseMsg(sessionId: session, channelParam: channelParamMsg(P.eqFlatten, n, values: [1])));
    notifyListeners();
  }

  /// Copia o EQ de um canal para outro (menu Ferramentas do EQ).
  void pasteEq(int from, int to) {
    const params = [
      P.eqOn, P.eqAtt, P.eqHpfOn, P.eqHpfFreq, P.eq1Type, P.eq4Type, P.eq1HpfOn, P.eq4LpfOn,
      P.eq1Q, P.eq1F, P.eq1G, P.eq2Q, P.eq2F, P.eq2G, P.eq3Q, P.eq3F, P.eq3G, P.eq4Q, P.eq4F, P.eq4G,
    ];
    for (final p in params) {
      setParam(to, p, value(from, p));
    }
  }

  /// Abre um canal na tela de detalhe: pede o canal inteiro se preciso.
  void openChannel(int n) {
    if (n < 0 || n >= ch.length || !online) return;
    if (!ch[n].synced) _sendCommand(Cmd.syncChannel, lo: n, hi: n);
    if (settings.followCh) _sendGeneral(Gen.selChannel, 0, n);
  }

  // ================================================================ gerais

  void _sendGeneral(int param, int index, int value) {
    _send(baseMsg(sessionId: session, generalParam: generalParamMsg(param, index, values: [value])));
  }

  void toggleMuteMaster(int i) {
    if (i < 0 || i >= 8) return;
    muteMaster[i] = !muteMaster[i];
    _sendGeneral(Gen.muteMaster, i, muteMaster[i] ? 1 : 0);
    notifyListeners();
  }

  void syncMuteMaster() {
    if (online && !muteSynced) _sendCommand(Cmd.muteMasterSync);
  }

  void setMeters(bool on) {
    settings.useMeters = on;
    saveSettings();
    if (online) _sendGeneral(Gen.meters, 0, on ? 1 : 0);
  }

  void setOutput(int param, int port, int v) {
    if (port < 0 || port >= outputs.length) return;
    final o = outputs[port];
    if (param == Gen.outAtt) o.att = v;
    if (param == Gen.outDelayOn) o.delayOn = v;
    if (param == Gen.outDelayTime) o.delayTime = v;
    if (param == Gen.outPhase) o.phase = v;
    _sendGeneral(param, port, v);
    notifyListeners();
  }

  // ---- GEQ e racks

  void syncRacks() {
    if (online) _sendCommand(Cmd.rackSync);
  }

  void syncGeq(int rack) {
    if (online && !(geq[rack]?.synced ?? false)) _sendCommand(Cmd.geqSync, lo: rack);
  }

  void setGeq(int rack, int param, int index, int v) {
    final r = geq[rack] ??= GeqRack();
    var val = v;
    if (param == Geq.band) {
      if (index < 0 || index >= r.bands.length) return;
      val = v.clamp(-150, 150);
      if (r.bands[index] == val) return;
      r.bands[index] = val;
    } else if (param == Geq.on) {
      r.on = v != 0;
    } else if (param == Geq.link) {
      r.link = v;
    }
    _send(baseMsg(
        sessionId: session, geqSetParam: geqSetParamMsg(param, rack, index: index, values: [val])));
    notifyListeners();
  }

  void flattenGeq(int rack) {
    final r = geq[rack] ??= GeqRack();
    for (int i = 0; i < r.bands.length; i++) {
      r.bands[i] = 0;
    }
    _send(baseMsg(
        sessionId: session,
        geqSetParam:
            geqSetParamMsg(Geq.band, rack, index: 0, values: List.filled(r.bands.length, 0))));
    notifyListeners();
  }

  @override
  void dispose() {
    _meterReset?.cancel();
    _sub?.cancel();
    _t?.close();
    _notices.close();
    meterTick.dispose();
    super.dispose();
  }
}
