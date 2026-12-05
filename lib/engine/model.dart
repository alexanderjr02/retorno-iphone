// Tipos de estado do app (equivalente aos campos de Global no APK).
import '../proto/faderspeak.dart';

enum ConnState { offline, connecting, online }

/// Camada de faders na tela principal.
enum Layer { inputs1, inputs2, stin, master, custom, outputs }

/// O que os faders controlam. SOF = envio para uma mix (retorno in-ear).
enum FaderMode { foh, sof, mof, master, outportAtt, outportDelay }

enum DisplayMode { normal, faderOnly, buttons }

/// Como o fader reage ao toque (SnapModes do APK).
enum SnapMode { lock, never, maybe, always }

class Channel {
  String name;
  String hardName = '';
  bool synced = false;
  int sub;
  int type;
  final Map<int, int> p = {};
  final Map<int, Map<int, int>> ix = {};
  final Map<int, int> meters = {};
  Channel(this.name, this.type, this.sub);

  int get(int param) => p[param] ?? Ranges.defaultOf(param);
  int getIx(int param, int i) => ix[param]?[i] ?? Ranges.defaultOf(param);
}

class Access {
  final bool active, channel, mainMix, masters, rack;
  final List<bool> mixes, matrices, channels;
  const Access({
    this.active = true,
    this.channel = true,
    this.mainMix = true,
    this.masters = true,
    this.rack = true,
    this.mixes = const [],
    this.matrices = const [],
    this.channels = const [],
  });
  bool mix(int i) => i >= 0 && i < mixes.length && mixes[i];
  bool matrix(int i) => i >= 0 && i < matrices.length && matrices[i];
  bool get anyMix => mixes.any((b) => b);
  bool get anyMatrix => matrices.any((b) => b);
}

class SysInfo {
  final int consoleType, offInput, offStin, offMix, offMatrix, offStereo, offMonitor;
  final int maxInputs, maxStin, maxMix, maxMatrix;
  final String label;
  const SysInfo({
    required this.consoleType,
    required this.offInput,
    required this.offStin,
    required this.offMix,
    required this.offMatrix,
    required this.offStereo,
    required this.offMonitor,
    required this.maxInputs,
    required this.maxStin,
    required this.maxMix,
    required this.maxMatrix,
    required this.label,
  });

  static const consoleNames = ['LS9', 'M7CL', 'PM5D', '01V96', 'Mesa'];
  String get consoleName =>
      consoleType >= 0 && consoleType < consoleNames.length ? consoleNames[consoleType] : 'Mesa';
  bool get isM7cl => consoleType == 1;

  int get totalChannels {
    final ends = [
      offInput + maxInputs,
      offStin + maxStin,
      offMix + maxMix,
      offMatrix + maxMatrix,
      offStereo + 3,
      offMonitor + 1,
    ];
    return ends.reduce((a, b) => a > b ? a : b);
  }
}

class OutPort {
  String name;
  int att = 0, delayOn = 0, delayTime = 0, phase = 0;
  OutPort(this.name);
}

class GeqRack {
  bool synced = false;
  int type = 0, bandsAvail = 31, link = 0, linkLR = 0;
  bool on = false;
  final List<int> bands = List.filled(31, 0);
}

class RackSlot {
  int type = 0, source = 0;
}

/// Faixas e valores padrao (Global.initParams do APK).
class Ranges {
  static const Map<int, List<int>> _r = {
    // param: [padrao, min, max]
    P.ha: [0, 0, 72],
    P.fader: [0, 0, 1023],
    P.on: [1, 0, 1],
    P.name: [0, 0, 8],
    P.pan: [0, -63, 63],
    P.balance: [0, -63, 63],
    P.group: [0, 0, 40],
    P.busType: [1, 0, 2],
    P.patchIn: [0, 0, 120],
    P.eqHpfFreq: [28, 4, 63],
    P.eqAtt: [0, -960, 240],
    P.eq1Q: [23, 0, 40], P.eq2Q: [23, 0, 40], P.eq3Q: [23, 0, 40], P.eq4Q: [23, 0, 40],
    P.eq1F: [36, 4, 124], P.eq2F: [72, 4, 124], P.eq3F: [96, 4, 124], P.eq4F: [112, 4, 124],
    P.eq1G: [0, -180, 180], P.eq2G: [0, -180, 180], P.eq3G: [0, -180, 180], P.eq4G: [0, -180, 180],
    P.sendToMix: [0, 0, 1023],
    P.sendToMixPan: [0, -63, 63],
    P.sendToMatrix: [0, 0, 1023],
    P.sendToMatrixPan: [0, -63, 63],
    P.dyn0Type: [0, 0, 6],
    P.dyn0Attack: [0, 0, 120],
    P.dyn0Range: [-56, -70, 0],
    P.dyn0Hold: [60, 0, 215],
    P.dyn0Decay: [44, 0, 159],
    P.dyn0Ratio: [0, 0, 15],
    P.dyn0Gain: [0, 0, 180],
    P.dyn0Knee: [0, 0, 89],
    P.dyn0Threshold: [-260, -540, 0],
    P.dyn1Type: [2, 0, 6],
    P.dyn1Attack: [30, 0, 120],
    P.dyn1Range: [-56, -70, 0],
    P.dyn1Hold: [60, 0, 215],
    P.dyn1Release: [37, 0, 159],
    P.dyn1Ratio: [6, 0, 15],
    P.dyn1Gain: [0, 0, 180],
    P.dyn1Knee: [2, 0, 89],
    P.dyn1Threshold: [-80, -540, 0],
    P.meterDyn0Gr: [126, 0, 128],
    P.meterDyn1Gr: [126, 0, 128],
  };

  static int defaultOf(int p) => _r[p]?[0] ?? 0;
  static int minOf(int p) => _r[p]?[1] ?? 0;
  static int maxOf(int p) {
    final r = _r[p];
    if (r != null) return r[2];
    if (P.meters.contains(p)) return 128;
    return 1; // liga/desliga
  }

  static int clamp(int p, int v) {
    if (p == P.name || p == P.hardName) return v;
    final lo = minOf(p), hi = maxOf(p);
    return v < lo ? lo : (v > hi ? hi : v);
  }
}
