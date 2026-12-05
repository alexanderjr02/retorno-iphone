// Configurações salvas (mesmas chaves do app Android).
import 'model.dart';

abstract class SettingsStore {
  Future<Map<String, Object>> load();
  Future<void> save(Map<String, Object> values);
}

class MemoryStore implements SettingsStore {
  Map<String, Object> data;
  MemoryStore([Map<String, Object>? d]) : data = {...?d};
  @override
  Future<Map<String, Object>> load() async => {...data};
  @override
  Future<void> save(Map<String, Object> values) async => data = {...values};
}

class Settings {
  String host = '';
  int port = 12301;
  String user = '';
  String password = '';
  bool keepAwake = false;
  bool cueButtons = true;
  bool useMeters = true;
  bool followCh = false;
  bool twirl = true;
  int faderDelayMs = 150;
  SnapMode snap = SnapMode.maybe;
  List<int> customLayer = [0, 1, 2, 3, 8, 9, 10, 11];
  int lastMix = -1;
  bool lastWasMatrix = false;

  static const faderDelayOptions = [0, 50, 100, 150, 250, 500];

  Map<String, Object> toMap() => {
        'ServerHost': host,
        'ServerPort': port.toString(),
        'UserName': user,
        'Password': password,
        'KeepScreenOn': keepAwake,
        'CueButtons': cueButtons,
        'UseMeters': useMeters,
        'FollowCh': followCh,
        'TwirlMode': twirl,
        'FaderDelay': faderDelayMs,
        'SnapMode': snap.index,
        'CustomLayer': customLayer.join(','),
        'LastMix': lastMix,
        'LastWasMatrix': lastWasMatrix,
      };

  static Settings fromMap(Map<String, Object> m) {
    final s = Settings();
    T get<T>(String k, T d) {
      final v = m[k];
      return v is T ? v : d;
    }

    s.host = get('ServerHost', '');
    s.port = int.tryParse(get('ServerPort', '12301')) ?? 12301;
    s.user = get('UserName', '');
    s.password = get('Password', '');
    s.keepAwake = get('KeepScreenOn', false);
    s.cueButtons = get('CueButtons', true);
    s.useMeters = get('UseMeters', true);
    s.followCh = get('FollowCh', false);
    s.twirl = get('TwirlMode', true);
    s.faderDelayMs = get('FaderDelay', 150);
    final snap = get('SnapMode', 2);
    s.snap = SnapMode.values[snap.clamp(0, SnapMode.values.length - 1)];
    final cl = get('CustomLayer', '0,1,2,3,8,9,10,11');
    s.customLayer = cl
        .split(',')
        .map((e) => int.tryParse(e.trim()))
        .whereType<int>()
        .toList();
    s.lastMix = get('LastMix', -1);
    s.lastWasMatrix = get('LastWasMatrix', false);
    return s;
  }
}
