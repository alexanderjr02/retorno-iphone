// Conversao de valores da mesa para texto, com as tabelas do APK.
import '../proto/faderspeak.dart';
import 'tables.dart' as tb;

/// Posicao do fader na tela (0..1023) para um valor (0..1023): faderMap[valor].
double faderPos(int value) => tb.faderMap[value.clamp(0, 1023)];

/// Valor mais proximo de uma posicao (FaderControl.fuzzyFind).
int faderValueAt(double pos) {
  final m = tb.faderMap;
  if (pos <= m.first) return 0;
  if (pos >= m.last) return m.length - 1;
  int lo = 0, hi = m.length - 1;
  while (hi - lo > 1) {
    final mid = (lo + hi) >> 1;
    if (m[mid] <= pos) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return (pos - m[lo]) <= (m[hi] - pos) ? lo : hi;
}

String _dbText(double db) {
  if (db <= -900) return '-inf';
  final s = db.abs() >= 10 ? db.toStringAsFixed(0) : db.toStringAsFixed(1);
  return db > 0 ? '+$s' : s;
}

/// dB de um fader de canal/envio (dbMap) ou de barramento (dbMapBus).
String faderDb(int value, {bool bus = false}) {
  final m = bus ? tb.dbMapBus : tb.dbMap;
  return _dbText(m[value.clamp(0, 1023)]);
}

String pan(int v) {
  final i = (v + 63).clamp(0, tb.PanMap.length - 1);
  final s = tb.PanMap[i];
  return s == 'L0' || s == 'R0' || v == 0 ? 'C' : s;
}

String ha(int v) => '${tb.HAMap[v.clamp(0, tb.HAMap.length - 1)]} dB';
String freq(int v) => '${tb.freqMap[v.clamp(0, tb.freqMap.length - 1)]} Hz';
String q(int v) => tb.qMap[v.clamp(0, tb.qMap.length - 1)];
String div10(int v, {String unit = 'dB'}) {
  final d = v / 10.0;
  return '${d > 0 ? '+' : ''}${d.toStringAsFixed(1)} $unit';
}

String ratio(int v) => tb.ratioMap[v.clamp(0, tb.ratioMap.length - 1)];
String knee(int v) => tb.kneeMap[v.clamp(0, tb.kneeMap.length - 1)];
String kneeWidth(int v) => tb.kneeWidthMap[v.clamp(0, tb.kneeWidthMap.length - 1)];
String expanderGain(int v) => tb.expanderGainMap[v.clamp(0, tb.expanderGainMap.length - 1)];
String compGain(int v) => tb.companderGainMap[v.clamp(0, tb.companderGainMap.length - 1)];
String range(int v) => v <= -70 ? '-inf' : '$v dB';
String ms(int v) => '$v ms';
String outputDelay(int v) => '${(v / 100).toStringAsFixed(2)} ms';
List<String> get geqBands => tb.GEQmap;

/// Texto de um parametro de canal na tela de detalhe.
String paramText(int param, int v, {int dynType = 0}) {
  switch (param) {
    case P.fader:
    case P.sendToMix:
    case P.sendToMatrix:
      return faderDb(v);
    case P.ha:
      return ha(v);
    case P.pan:
    case P.balance:
    case P.sendToMixPan:
    case P.sendToMatrixPan:
      return pan(v);
    case P.eqHpfFreq:
    case P.eq1F:
    case P.eq2F:
    case P.eq3F:
    case P.eq4F:
      return freq(v);
    case P.eq1Q:
    case P.eq2Q:
    case P.eq3Q:
    case P.eq4Q:
      return q(v);
    case P.eq1G:
    case P.eq2G:
    case P.eq3G:
    case P.eq4G:
    case P.eqAtt:
    case P.dyn0Threshold:
    case P.dyn1Threshold:
      return div10(v);
    case P.dyn0Range:
    case P.dyn1Range:
      return range(v);
    case P.dyn0Attack:
    case P.dyn1Attack:
      return ms(v);
    case P.dyn0Ratio:
    case P.dyn1Ratio:
      return ratio(v);
    case P.dyn0Knee:
    case P.dyn1Knee:
      return knee(v);
    case P.dyn1Gain:
    case P.dyn0Gain:
      return div10(v);
    default:
      return '$v';
  }
}

const dynTypes = ['Gate', 'Duck', 'Comp', 'Expand', 'CmpdrH', 'CmpdrS', 'De-Ess'];
