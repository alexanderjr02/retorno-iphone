// Esquema FaderSpeak recuperado do APK 3.1.1 (ver docs/analise/faderspeak.proto).
// Numeros dos campos e das enums conferidos com o descritor embutido no app.
import 'dart:typed_data';

import 'pb.dart';

/// Versao que o app Android envia no login. O servidor recusa versoes antigas.
const String kProtocolVersion = '20151123.0';
const int kDefaultPort = 12301;

class Cmd {
  static const none = 0, sendParam = 1, syncParam = 2, syncChannel = 3,
      getSys = 4, goodbye = 9, channelSync = 10, busSync = 11, geqSync = 12,
      rackSync = 13, outportSync = 14, muteMasterSync = 15, resync = 16;
}

class ChType {
  static const none = 0, input = 1, stin = 2, mix = 3, matrix = 4, stereo = 5,
      monitor = 6;
}

class P {
  static const none = 0, ha = 1, phantom = 2, phase = 3, fader = 4,
      relativeHa = 5, relativeFader = 6, on = 7, cue = 8, name = 9, pan = 10,
      balance = 11, group = 12, pair = 13, busType = 14, panLink = 15,
      muteGroup = 16, dcaGroup = 17, insertOn = 18, directOutOn = 19,
      toStereoOn = 20, toMonoOn = 21, patchIn = 22, eqHpfOn = 23,
      eqHpfFreq = 24, eqAtt = 25, eqType = 26, eqOn = 27, eq1Type = 28,
      eq4Type = 29, eq1HpfOn = 30, eq4LpfOn = 31,
      eq1Q = 32, eq1F = 33, eq1G = 34, eq2Q = 35, eq2F = 36, eq2G = 37,
      eq3Q = 38, eq3F = 39, eq3G = 40, eq4Q = 41, eq4F = 42, eq4G = 43,
      sendToMix = 44, sendToMixOn = 45, sendToMixPre = 46, sendToMixPan = 47,
      sendToMatrix = 48, sendToMatrixOn = 49, sendToMatrixPre = 50,
      sendToMatrixPan = 51,
      dyn0On = 52, dyn0Type = 53, dyn0Attack = 54, dyn0Range = 55,
      dyn0Hold = 56, dyn0Decay = 57, dyn0Ratio = 58, dyn0Gain = 59,
      dyn0Knee = 60, dyn0Threshold = 61,
      dyn1On = 62, dyn1Type = 63, dyn1Attack = 64, dyn1Range = 65,
      dyn1Hold = 66, dyn1Release = 67, dyn1Ratio = 68, dyn1Gain = 69,
      dyn1Knee = 70, dyn1Threshold = 71,
      eqFlatten = 72, meterPre = 73, type = 74, hardName = 75,
      meterDyn0In = 76, meterDyn1In = 77, meterDyn0Gr = 78, meterDyn1Gr = 79,
      meterEqIn = 80, meterEqOut = 81, meterPost = 82;

  static const meters = {
    meterPre, meterDyn0In, meterDyn1In, meterDyn0Gr, meterDyn1Gr, meterEqIn,
    meterEqOut, meterPost,
  };

  /// Parametros que tem indice (mix, matriz, grupo).
  static const indexed = {
    muteGroup, dcaGroup, sendToMix, sendToMixOn, sendToMixPre, sendToMixPan,
    sendToMatrix, sendToMatrixOn, sendToMatrixPre, sendToMatrixPan,
  };
}

class Geq {
  static const none = 0, type = 1, bandsAvail = 2, link = 3, linkLR = 4,
      on = 5, band = 6, source = 7;
}

class Msg {
  static const ok = 0, fail = 1, auth = 2, denied = 3, consoleOnline = 5,
      consoleOffline = 6, bcast = 9;
}

class Gen {
  static const none = 0, muteMaster = 1, selChannel = 2, meters = 3,
      outNone = 5, outDelayOn = 6, outDelayTime = 7, outPhase = 8, outAtt = 9,
      outName = 10, outCount = 11, outAll = 12;
}

/// Campos de BaseMessage.
class F {
  static const command = 1, channelParam = 2, genMessage = 3, userRecord = 4,
      sysStatus = 5, channelSync = 6, busSync = 7, geqSync = 8, rackSync = 9,
      sessionId = 10, userName = 11, passHash = 12, geqSetParam = 13,
      version = 14, generalParam = 15, meterData = 16;
}

// ---------------------------------------------------------------- envio

PbWriter commandMsg(int command,
    {int param = P.none, int? chType, int? lo, int? hi, int? idxLo, int? idxHi}) {
  final w = PbWriter()
    ..int32(1, command)
    ..int32(2, param);
  if (chType != null) w.int32(3, chType);
  if (lo != null) w.int32(5, lo);
  if (hi != null) w.int32(6, hi);
  if (idxLo != null) w.int32(7, idxLo);
  if (idxHi != null) w.int32(8, idxHi);
  return w;
}

PbWriter channelParamMsg(int param, int channel,
    {int? index, List<int> values = const [], List<String> strs = const []}) {
  final w = PbWriter()
    ..int32(1, param)
    ..int32(3, channel);
  if (index != null) w.int32(4, index);
  for (final v in values) {
    w.int32(5, v);
  }
  for (final s in strs) {
    w.string(16, s);
  }
  return w;
}

PbWriter generalParamMsg(int param, int index,
    {int? subindex, bool? request, List<int> values = const [], List<String> strs = const []}) {
  final w = PbWriter()
    ..int32(1, param)
    ..int32(2, index);
  if (subindex != null) w.int32(3, subindex);
  if (request != null) w.boolean(4, request);
  for (final v in values) {
    w.int32(6, v);
  }
  for (final s in strs) {
    w.string(7, s);
  }
  return w;
}

PbWriter geqSetParamMsg(int param, int rack, {int? index, List<int> values = const []}) {
  final w = PbWriter()
    ..int32(1, param)
    ..int32(2, rack);
  if (index != null) w.int32(3, index);
  for (final v in values) {
    w.int32(4, v);
  }
  return w;
}

/// Embrulha numa BaseMessage com o sessionID atual.
Uint8List baseMsg({
  required int sessionId,
  PbWriter? command,
  PbWriter? channelParam,
  PbWriter? generalParam,
  PbWriter? geqSetParam,
  String? userName,
  String? passHash,
  String? version,
}) {
  final w = PbWriter();
  if (command != null) w.message(F.command, command);
  if (channelParam != null) w.message(F.channelParam, channelParam);
  w.int32(F.sessionId, sessionId);
  if (userName != null) w.string(F.userName, userName);
  if (passHash != null) w.string(F.passHash, passHash);
  if (geqSetParam != null) w.message(F.geqSetParam, geqSetParam);
  if (version != null) w.string(F.version, version);
  if (generalParam != null) w.message(F.generalParam, generalParam);
  return w.toBytes();
}

/// Moldura: 4 bytes big-endian com o tamanho, depois a mensagem.
Uint8List frame(Uint8List msg) {
  final out = Uint8List(msg.length + 4);
  final n = msg.length;
  out[0] = (n ~/ 16777216) % 256;
  out[1] = (n ~/ 65536) % 256;
  out[2] = (n ~/ 256) % 256;
  out[3] = n % 256;
  out.setRange(4, out.length, msg);
  return out;
}

/// Junta pedacos do TCP e devolve mensagens inteiras.
class FrameReader {
  final BytesBuilder _buf = BytesBuilder(copy: true);
  static const int maxFrame = 16 * 1024 * 1024;

  List<Uint8List> add(List<int> chunk) {
    _buf.add(chunk);
    final out = <Uint8List>[];
    var data = _buf.takeBytes();
    var p = 0;
    while (data.length - p >= 4) {
      final n = data[p] * 16777216 + data[p + 1] * 65536 + data[p + 2] * 256 + data[p + 3];
      if (n > maxFrame) throw const FormatException('moldura grande demais');
      if (data.length - p - 4 < n) break;
      out.add(Uint8List.fromList(data.sublist(p + 4, p + 4 + n)));
      p += 4 + n;
    }
    if (p < data.length) _buf.add(data.sublist(p));
    return out;
  }
}

/// ChannelSync: numero do campo -> (parametro, indice). Indice -1 quer dizer
/// campo repetido em que a posicao na lista e o indice (envios para mix/matriz).
(int, int?)? channelSyncField(int f) {
  if (f == 2) return (P.type, null);
  if (f >= 3 && f <= 17) return (f - 2, null);
  if (f >= 18 && f <= 25) return (P.muteGroup, f - 18);
  if (f >= 26 && f <= 33) return (P.dcaGroup, f - 26);
  if (f >= 34 && f <= 59) return (f - 16, null);
  if (f >= 60 && f <= 79) return (f - 8, null);
  if (f == 80) return (P.hardName, null);
  if (f >= 81 && f <= 88) return (P.sendToMix + (f - 81), -1);
  return null;
}

/// Inverso de [channelSyncField] para parametros sem indice.
int? channelSyncFieldOf(int param) {
  if (param == P.type) return 2;
  if (param >= 1 && param <= 15) return param + 2;
  if (param >= 18 && param <= 43) return param + 16;
  if (param >= 52 && param <= 71) return param + 8;
  if (param == P.hardName) return 80;
  return null;
}

/// Campos de ChannelSync que sao texto.
const Set<int> channelSyncStringFields = {11, 80};
