// Mesa simulada que fala FaderSpeak como o servidor do PC.
//
// Usada nos testes e no modo demonstração (servidor "demo"). Imita uma 01V96:
// 32 entradas, 4 pares estéreo, 8 aux, 8 bus, stereo. Os nomes das contas e o
// comportamento seguem o que o app Android espera; o servidor real pode
// diferir em detalhes que não aparecem no APK.
import 'dart:math';
import 'dart:typed_data';

import '../net/md5.dart';
import '../proto/faderspeak.dart';
import '../proto/pb.dart';

class SimUser {
  final int id;
  final String name;
  final String password;
  final bool mainMix;
  final List<bool> mixes;
  final List<bool> matrices;
  final bool masters;
  final bool rack;
  const SimUser(this.id, this.name, this.password,
      {this.mainMix = false,
      this.mixes = const [],
      this.matrices = const [],
      this.masters = false,
      this.rack = false});
}

class ConsoleSim {
  // Layout da mesa simulada.
  static const int offInput = 0, maxInputs = 32;
  static const int offStin = 32, maxStin = 8;
  static const int offMix = 40, maxMix = 8;
  static const int offMatrix = 48, maxMatrix = 8;
  static const int offStereo = 56, offMonitor = 59;
  static const int total = 60;
  static const int outputs = 16;

  final List<SimUser> users;
  final Random _rnd = Random(7);
  int _nextSession = 1000;
  int session = 0;
  SimUser? user;
  bool metersOn = false;

  /// Últimos comandos recebidos (para os testes conferirem).
  final List<PbMsg> received = [];

  final Map<int, Map<int, int>> _p = {};
  final Map<int, Map<int, Map<int, int>>> _ix = {};
  final Map<int, String> _names = {};
  final List<int> muteMaster = List.filled(8, 0);
  final Map<int, List<int>> geqBands = {};
  final Map<int, int> geqOn = {};
  final Map<int, Map<int, int>> outPort = {}; // param -> (porta -> valor)

  ConsoleSim({List<SimUser>? users})
      : users = users ??
            const [
              SimUser(1, 'admin', '',
                  mainMix: true,
                  mixes: [true, true, true, true, true, true, true, true],
                  matrices: [true, true, true, true, true, true, true, true],
                  masters: true,
                  rack: true),
              SimUser(2, 'bateria', '1234', mixes: [true]),
            ] {
    const nomes = [
      'Bumbo', 'Caixa', 'Tom 1', 'Tom 2', 'Surdo', 'OH L', 'OH R', 'Baixo',
      'Guit 1', 'Guit 2', 'Teclado', 'Violao', 'Voz 1', 'Voz 2', 'Voz 3', 'Pastor',
    ];
    for (int ch = 0; ch < total; ch++) {
      final p = _p[ch] = {
        P.fader: 0, P.on: 1, P.cue: 0, P.pan: 0, P.ha: 30, P.phantom: 0,
        P.phase: 0, P.eqOn: 1, P.eqAtt: 0, P.eqHpfOn: 0, P.eqHpfFreq: 28,
        P.eq1Q: 23, P.eq1F: 36, P.eq1G: 0, P.eq2Q: 23, P.eq2F: 72, P.eq2G: 0,
        P.eq3Q: 23, P.eq3F: 96, P.eq3G: 0, P.eq4Q: 23, P.eq4F: 112, P.eq4G: 0,
        P.dyn0On: 0, P.dyn0Type: 0, P.dyn0Threshold: -260, P.dyn0Range: -56,
        P.dyn0Attack: 0, P.dyn0Hold: 60, P.dyn0Decay: 44,
        P.dyn1On: 0, P.dyn1Type: 2, P.dyn1Threshold: -80, P.dyn1Ratio: 6,
        P.dyn1Attack: 30, P.dyn1Release: 37, P.dyn1Gain: 0, P.dyn1Knee: 2,
        P.toStereoOn: 1, P.toMonoOn: 0, P.busType: 1,
      };
      p[P.type] = typeOf(ch);
      p[P.fader] = ch < offMix ? 700 + _rnd.nextInt(150) : 823;
      _ix[ch] = {
        P.sendToMix: {for (int m = 0; m < maxMix; m++) m: ch < 16 ? 500 + _rnd.nextInt(200) : 0},
        P.sendToMixOn: {for (int m = 0; m < maxMix; m++) m: 1},
        P.sendToMixPre: {for (int m = 0; m < maxMix; m++) m: 1},
        P.sendToMixPan: {for (int m = 0; m < maxMix; m++) m: 0},
        P.sendToMatrix: {for (int m = 0; m < maxMatrix; m++) m: 0},
        P.sendToMatrixOn: {for (int m = 0; m < maxMatrix; m++) m: 1},
        P.sendToMatrixPre: {for (int m = 0; m < maxMatrix; m++) m: 0},
        P.sendToMatrixPan: {for (int m = 0; m < maxMatrix; m++) m: 0},
        P.muteGroup: {for (int g = 0; g < 8; g++) g: 0},
        P.dcaGroup: {for (int g = 0; g < 8; g++) g: 0},
      };
      if (ch < nomes.length) _names[ch] = nomes[ch];
    }
    for (int m = 0; m < maxMix; m++) {
      _names[offMix + m] = m == 0 ? 'Bateria' : (m == 1 ? 'Baixo' : 'Aux ${m + 1}');
    }
    _names[offStin] = 'PC L';
    _names[offStin + 1] = 'PC R';
    for (int r = 0; r < 4; r++) {
      geqBands[r] = List.filled(31, 0);
      geqOn[r] = 0;
    }
    for (int o = 0; o < outputs; o++) {
      (outPort[Gen.outAtt] ??= {})[o] = 0;
      (outPort[Gen.outDelayOn] ??= {})[o] = 0;
      (outPort[Gen.outDelayTime] ??= {})[o] = 0;
      (outPort[Gen.outPhase] ??= {})[o] = 0;
    }
  }

  static int typeOf(int ch) {
    if (ch < offStin) return ChType.input;
    if (ch < offMix) return ChType.stin;
    if (ch < offMatrix) return ChType.mix;
    if (ch < offStereo) return ChType.matrix;
    if (ch < offMonitor) return ChType.stereo;
    return ChType.monitor;
  }

  int param(int ch, int p) => _p[ch]?[p] ?? 0;
  int indexed(int ch, int p, int i) => _ix[ch]?[p]?[i] ?? 0;

  Uint8List _base(void Function(PbWriter w) fill) {
    final w = PbWriter();
    fill(w);
    w.int32(F.sessionId, session);
    return w.toBytes();
  }

  PbWriter _sysStatus() => PbWriter()
    ..int32(1, 3) // O1V96V2
    ..int32(2, 1)
    ..int32(3, 1)
    ..int32(4, 48)
    ..int32(10, offInput)
    ..int32(11, offStin)
    ..int32(12, offMix)
    ..int32(13, offMatrix)
    ..int32(14, offStereo)
    ..int32(15, offMonitor)
    ..int32(16, maxInputs)
    ..int32(17, maxStin)
    ..int32(18, maxMix)
    ..int32(19, maxMatrix)
    ..string(32, '01V96 Demo');

  PbWriter _userRecord(SimUser u) {
    final w = PbWriter()
      ..int32(1, u.id)
      ..string(2, u.name)
      ..string(3, md5Hex(u.password))
      ..boolean(4, true)
      ..boolean(5, u.mainMix)
      ..boolean(6, u.mainMix);
    for (int m = 0; m < 16; m++) {
      w.boolean(7, m < u.mixes.length && u.mixes[m]);
    }
    for (int m = 0; m < 8; m++) {
      w.boolean(8, m < u.matrices.length && u.matrices[m]);
    }
    w.boolean(10, u.masters);
    w.boolean(11, u.rack);
    return w;
  }

  PbWriter _genMessage(int type, [String? text]) {
    final w = PbWriter()..int32(1, type);
    if (text != null) w.string(2, text);
    return w;
  }

  PbWriter _channelSync(int ch) {
    final w = PbWriter()..int32(1, ch);
    final p = _p[ch]!;
    final fields = <int, int>{};
    p.forEach((param, v) {
      final f = channelSyncFieldOf(param);
      if (f != null && !channelSyncStringFields.contains(f)) fields[f] = v;
    });
    for (final f in fields.keys.toList()..sort()) {
      if (f == 11) continue;
      w.int32(f, fields[f]!);
      if (f == 10) w.string(11, _names[ch] ?? '');
    }
    for (int g = 0; g < 8; g++) {
      w.boolean(18 + g, indexed(ch, P.muteGroup, g) != 0);
    }
    for (int k = 0; k < 8; k++) {
      final param = P.sendToMix + k;
      final n = k < 4 ? maxMix : maxMatrix;
      for (int i = 0; i < n; i++) {
        w.int32(81 + k, indexed(ch, param, i));
      }
    }
    return w;
  }

  PbWriter _busSync(int bus) {
    final w = PbWriter()
      ..int32(1, bus)
      ..int32(2, 0);
    final count = bus == offStereo ? total : offMix;
    final isMix = bus >= offMix && bus < offMatrix;
    final isMatrix = bus >= offMatrix && bus < offStereo;
    final idx = isMix ? bus - offMix : bus - offMatrix;
    List<int> col(int Function(int ch) f) => [for (int ch = 0; ch < count; ch++) f(ch)];
    final types = col(typeOf);
    final on = col((ch) => isMix
        ? indexed(ch, P.sendToMixOn, idx)
        : isMatrix
            ? indexed(ch, P.sendToMatrixOn, idx)
            : param(ch, P.on));
    final pos = col((ch) => isMix ? indexed(ch, P.sendToMixPre, idx) : 0);
    final level = col((ch) => isMix
        ? indexed(ch, P.sendToMix, idx)
        : isMatrix
            ? indexed(ch, P.sendToMatrix, idx)
            : param(ch, P.fader));
    final pan = col((ch) => isMix ? indexed(ch, P.sendToMixPan, idx) : param(ch, P.pan));
    for (final v in types) {
      w.int32(3, v);
    }
    for (final v in on) {
      w.int32(4, v);
    }
    for (final v in pos) {
      w.int32(5, v);
    }
    for (int ch = 0; ch < count; ch++) {
      w.int32(6, param(ch, P.cue));
    }
    for (final v in level) {
      w.int32(7, v);
    }
    for (final v in pan) {
      w.int32(8, v);
    }
    for (int ch = 0; ch < count; ch++) {
      w.string(10, _names[ch] ?? '');
    }
    for (int ch = 0; ch < count; ch++) {
      w.int32(12, (typeOf(ch) == ChType.stin) ? 1 : 0);
    }
    for (int ch = 0; ch < count; ch++) {
      w.int32(14, 1);
    }
    return w;
  }

  /// Trata uma mensagem do celular e devolve as respostas (sem moldura).
  List<Uint8List> handle(Uint8List data) {
    final m = PbMsg.parse(data);
    received.add(m);
    final out = <Uint8List>[];

    if (m.has(F.userName) || m.has(F.passHash)) {
      final name = m.string(F.userName) ?? '';
      final hash = m.string(F.passHash) ?? '';
      final u = users.where((u) => u.name.toLowerCase() == name.toLowerCase()).firstOrNull;
      if (u == null || md5Hex(u.password) != hash) {
        out.add(_base((w) => w.message(F.genMessage,
            _genMessage(Msg.denied, 'Usuário ou senha inválidos.'))));
        return out;
      }
      user = u;
      session = _nextSession++;
      out.add(_base((w) => w
        ..message(F.genMessage, _genMessage(Msg.auth, 'Bem-vindo, ${u.name}'))
        ..message(F.userRecord, _userRecord(u))
        ..message(F.sysStatus, _sysStatus())
        ..string(F.version, kProtocolVersion)));
      out.add(_base((w) => w.message(F.genMessage, _genMessage(Msg.consoleOnline))));
      return out;
    }
    if (user == null) {
      out.add(_base((w) => w.message(F.genMessage, _genMessage(Msg.denied, 'Faça login.'))));
      return out;
    }

    final cmd = m.message(F.command);
    if (cmd != null) out.addAll(_command(cmd));
    final cp = m.message(F.channelParam);
    if (cp != null) out.addAll(_channelParam(cp));
    final gp = m.message(F.generalParam);
    if (gp != null) out.addAll(_generalParam(gp));
    final gq = m.message(F.geqSetParam);
    if (gq != null) {
      final param = gq.int32(1) ?? 0;
      final rack = gq.int32(2) ?? 0;
      final index = gq.int32(3) ?? 0;
      final vals = gq.int32s(4);
      if (param == Geq.band) {
        for (int k = 0; k < vals.length; k++) {
          final b = geqBands[rack];
          if (b != null && index + k < b.length) b[index + k] = vals[k];
        }
      } else if (param == Geq.on && vals.isNotEmpty) {
        geqOn[rack] = vals.first;
      }
    }
    return out;
  }

  List<Uint8List> _command(PbMsg c) {
    final cmd = c.int32(1) ?? 0;
    final lo = c.int32(5) ?? 0;
    final hi = c.int32(6) ?? lo;
    switch (cmd) {
      case Cmd.getSys:
        return [_base((w) => w.message(F.sysStatus, _sysStatus()))];
      case Cmd.busSync:
        return [_base((w) => w.message(F.busSync, _busSync(lo)))];
      case Cmd.channelSync:
      case Cmd.syncChannel:
        return [
          for (int ch = lo; ch <= max(lo, hi) && ch < total; ch++)
            _base((w) => w.message(F.channelSync, _channelSync(ch)))
        ];
      case Cmd.muteMasterSync:
        return [
          _base((w) => w.message(
              F.generalParam, generalParamMsg(Gen.muteMaster, 0, values: muteMaster)))
        ];
      case Cmd.geqSync:
        final rack = lo;
        final g = PbWriter()
          ..int32(1, rack)
          ..int32(2, 1)
          ..int32(3, 31)
          ..int32(4, 0)
          ..int32(5, 0)
          ..boolean(6, (geqOn[rack] ?? 0) != 0);
        for (final b in geqBands[rack] ?? List.filled(31, 0)) {
          g.int32(7, b);
        }
        return [_base((w) => w.message(F.geqSync, g))];
      case Cmd.rackSync:
        return [
          for (int r = 0; r < 8; r++)
            _base((w) => w.message(
                F.rackSync,
                PbWriter()
                  ..int32(1, r)
                  ..int32(2, r < 4 ? 1 : 0)
                  ..int32(3, 0)))
        ];
      case Cmd.goodbye:
        user = null;
        metersOn = false;
        return const [];
    }
    return const [];
  }

  List<Uint8List> _channelParam(PbMsg c) {
    final param = c.int32(1) ?? 0;
    final ch = c.int32(3) ?? 0;
    final index = c.int32(4);
    final vals = c.int32s(5);
    final strs = c.strings(16);
    if (ch < 0 || ch >= total) return const [];
    if (param == P.name && strs.isNotEmpty) {
      _names[ch] = strs.first;
    } else if (vals.isNotEmpty) {
      if (index != null && P.indexed.contains(param)) {
        (_ix[ch]![param] ??= {})[index] = vals.first;
      } else if (param == P.eqFlatten) {
        for (final g in [P.eq1G, P.eq2G, P.eq3G, P.eq4G]) {
          _p[ch]![g] = 0;
        }
      } else {
        _p[ch]![param] = vals.first;
      }
    }
    return const [];
  }

  List<Uint8List> _generalParam(PbMsg g) {
    final param = g.int32(1) ?? 0;
    final index = g.int32(2) ?? 0;
    final request = g.boolean(4) ?? false;
    final vals = g.int32s(6);
    if (param == Gen.meters) {
      metersOn = vals.isNotEmpty && vals.first != 0;
      return const [];
    }
    if (param == Gen.muteMaster && vals.isNotEmpty && index >= 0 && index < 8) {
      muteMaster[index] = vals.first;
      return const [];
    }
    if (request && param == Gen.outAll) {
      return [
        _base((w) => w.message(
            F.generalParam, generalParamMsg(Gen.outCount, 0, values: [outputs]))),
        _base((w) => w.message(F.generalParam,
            generalParamMsg(Gen.outName, 0, strs: [for (int o = 0; o < outputs; o++) 'Out ${o + 1}']))),
        for (final p in [Gen.outAtt, Gen.outDelayOn, Gen.outDelayTime, Gen.outPhase])
          _base((w) => w.message(F.generalParam,
              generalParamMsg(p, 0, values: [for (int o = 0; o < outputs; o++) outPort[p]![o]!]))),
      ];
    }
    if (outPort.containsKey(param) && vals.isNotEmpty) {
      outPort[param]![index] = vals.first;
    }
    return const [];
  }

  /// Leitura de medidores (chamada periodicamente quando ligados).
  Uint8List? meterFrame() {
    if (!metersOn || user == null) return null;
    final t = DateTime.now().millisecondsSinceEpoch / 1000.0;
    final vals = <int>[
      for (int ch = 0; ch < total; ch++)
        (ch < 16 || (ch >= offMix && ch < offMatrix) || ch >= offStereo)
            ? (70 + 40 * sin(t * 3 + ch) * sin(t * 1.3 + ch * 0.7)).round().clamp(0, 128)
            : 0
    ];
    return _base((w) => w.message(F.channelParam, channelParamMsg(P.meterPre, 0, values: vals)));
  }
}
