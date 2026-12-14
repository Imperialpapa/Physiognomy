import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../features/analysis/engine.dart';
import '../features/dialogue/answer.dart';
import '../features/reading/interpretation.dart';
import '../features/reading/rules.dart';
import '../features/timeline/slot_clock.dart';
import 'reading.dart';

/// 기록 저장소 (JSON Lines 파일 + 크롭 이미지).
///
/// 측정(readings), 풀이(interpretations), 대화 답변(answers)을 따로 쌓는다.
/// 설계서는 drift(SQLite)를 쓰지만, 프로토타입은 구조를 자주 바꾸므로 파일로 둔다.
/// 사진은 기기 밖으로 보내지 않는다. (공유는 사용자가 직접 누를 때만)
class ReadingStore {
  ReadingStore(this.dir);

  final Directory dir;
  final _changes = StreamController<void>.broadcast();

  /// 기록이 추가·삭제될 때마다 신호를 보낸다.
  /// (촬영 → 결과 → "한 번 더 측정"처럼 화면이 교체되면 push의 반환으로는 알 수 없어서)
  Stream<void> get changes => _changes.stream;

  void _notify() => _changes.add(null);

  static Future<ReadingStore> open() async {
    final docs = await getApplicationDocumentsDirectory();
    final store = ReadingStore(Directory('${docs.path}/gisaek_p0'));
    await store._ensureDirs();
    return store;
  }

  Future<void> _ensureDirs() =>
      Directory('${dir.path}/crops').create(recursive: true);

  File get _readingsFile => File('${dir.path}/readings.jsonl');
  File get _interpretationsFile => File('${dir.path}/interpretations.jsonl');
  File get _answersFile => File('${dir.path}/answers.jsonl');
  File get _settingsFile => File('${dir.path}/settings.json');
  File get _ruleParamsFile => File('${dir.path}/rule_params.json');

  File fileOf(String relativePath) => File('${dir.path}/$relativePath');

  /// JSON Lines 파일을 읽는다. 깨진 줄은 건너뛴다.
  static Future<List<T>> _loadLines<T>(
    File f,
    T Function(Map<String, dynamic> json) parse,
  ) async {
    if (!await f.exists()) return [];
    final out = <T>[];
    for (final line in await f.readAsLines()) {
      if (line.trim().isEmpty) continue;
      try {
        out.add(parse(jsonDecode(line) as Map<String, dynamic>));
      } on Object {
        // 손상된 줄은 무시 (앱이 중간에 종료된 경우 등)
      }
    }
    return out;
  }

  static Future<void> _appendLine(File f, Map<String, Object?> json) =>
      f.writeAsString('${jsonEncode(json)}\n',
          mode: FileMode.append, flush: true);

  static Future<void> _rewriteLines(
    File f,
    Iterable<Map<String, Object?>> rows,
  ) async {
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(
      rows.map((r) => '${jsonEncode(r)}\n').join(),
      flush: true,
    );
    await tmp.rename(f.path);
  }

  /// 모든 측정 (시간순).
  Future<List<Reading>> loadAll() async {
    final out = await _loadLines(_readingsFile, Reading.fromJson);
    out.sort((a, b) => a.takenAt.compareTo(b.takenAt));
    return out;
  }

  Future<Reading> add({
    required BurstResult result,
    required DateTime takenAt,
    required SlotClock clock,
    required Map<String, Object?> context,
    required String platform,
  }) async {
    await _ensureDirs();
    // 파일에는 밀리초까지만 남으므로, 돌려주는 값도 같게 맞춘다.
    // (그러지 않으면 다시 읽은 자기 자신이 "조금 더 이른 측정"이 된다)
    takenAt = DateTime.fromMillisecondsSinceEpoch(takenAt.millisecondsSinceEpoch);
    final id = idFor(takenAt);
    final crop = 'crops/$id.jpg';
    final overlay = 'crops/${id}_zones.jpg';
    await fileOf(crop).writeAsBytes(result.cropJpg, flush: true);
    await fileOf(overlay).writeAsBytes(result.overlayJpg, flush: true);
    final reading = Reading(
      id: id,
      takenAt: takenAt,
      tzOffsetMin: takenAt.timeZoneOffset.inMinutes,
      dayKey: clock.dayKeyOf(takenAt),
      slot: clock.slotOf(takenAt),
      engineVersion: kEngineVersion,
      quality: result.quality,
      frameQualities: result.frameQualities,
      metrics: result.metrics,
      spread: result.spread,
      zones: result.zoneRects,
      zoneCounts: result.zoneCounts,
      context: context,
      cropPath: crop,
      overlayPath: overlay,
      platform: platform,
      warnings: result.warnings,
    );
    await _appendLine(_readingsFile, reading.toJson());
    _notify();
    return reading;
  }

  /// 측정 몇 개를 지운다 (이미지와 그 측정의 풀이 포함).
  /// 답변은 남긴다: 측정이 아니라 "하루"에 붙는 기록이다.
  Future<void> delete(Set<String> ids) async {
    final all = await loadAll();
    await _rewriteLines(_readingsFile, [
      for (final r in all)
        if (!ids.contains(r.id)) r.toJson(),
    ]);
    final interpretations = await loadInterpretations();
    if (interpretations.any((i) => ids.contains(i.readingId))) {
      await _rewriteLines(_interpretationsFile, [
        for (final i in interpretations)
          if (!ids.contains(i.readingId)) i.toJson(),
      ]);
    }
    for (final r in all.where((r) => ids.contains(r.id))) {
      for (final p in [r.cropPath, r.overlayPath]) {
        if (p == null) continue;
        final f = fileOf(p);
        if (await f.exists()) await f.delete();
      }
    }
    _notify();
  }

  /// 측정·풀이·답변과 이미지를 모두 지운다. 설정은 남긴다.
  Future<void> deleteAll() async {
    for (final f in [_readingsFile, _interpretationsFile, _answersFile]) {
      if (await f.exists()) await f.delete();
    }
    final crops = Directory('${dir.path}/crops');
    if (await crops.exists()) await crops.delete(recursive: true);
    await _ensureDirs();
    _notify();
  }

  // ── 풀이 · 답변 ────────────────────────────────────────────────

  /// 모든 풀이 (만든 순).
  Future<List<Interpretation>> loadInterpretations() async {
    final out =
        await _loadLines(_interpretationsFile, Interpretation.fromJson);
    out.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return out;
  }

  /// 풀이를 남긴다. 한 측정의 풀이는 한 번 정하면 바꾸지 않는다 (설계서 6.2절: 결과 고정).
  Future<void> addInterpretation(Interpretation interpretation) async {
    await _appendLine(_interpretationsFile, interpretation.toJson());
    _notify();
  }

  /// 모든 답변 (물은 순).
  Future<List<Answer>> loadAnswers() async {
    final out = await _loadLines(_answersFile, Answer.fromJson);
    out.sort((a, b) => a.askedAt.compareTo(b.askedAt));
    return out;
  }

  Future<void> addAnswer(Answer answer) =>
      _appendLine(_answersFile, answer.toJson());

  /// 규칙 숫자. `rule_params.json`이 있으면 그것을, 없으면 기본값을 쓴다.
  /// (데이터로 조정한 숫자를 앱을 다시 만들지 않고 바꿔 끼우는 자리. 설계서 10.4절)
  Future<RuleParams> loadRuleParams() async {
    try {
      if (!await _ruleParamsFile.exists()) return RuleParams.defaults;
      final j = jsonDecode(await _ruleParamsFile.readAsString());
      return j is Map<String, dynamic>
          ? RuleParams.fromJson(j)
          : RuleParams.defaults;
    } on Object {
      return RuleParams.defaults;
    }
  }

  // ── 설정 ──────────────────────────────────────────────────────

  Future<Map<String, Object?>> _loadSettings() async {
    try {
      if (!await _settingsFile.exists()) return {};
      final j = jsonDecode(await _settingsFile.readAsString());
      return j is Map<String, dynamic> ? j : {};
    } on Object {
      return {};
    }
  }

  Future<int> loadWakeMinutes() async {
    final v = (await _loadSettings())['wakeMinutes'];
    return v is int && v >= 0 && v < 1440 ? v : 7 * 60;
  }

  Future<void> saveWakeMinutes(int minutes) =>
      saveSetting('wakeMinutes', minutes);

  /// 설정 한 항목 (없으면 null).
  Future<Object?> loadSetting(String key) async => (await _loadSettings())[key];

  /// 설정 한 항목을 바꾼다. null 을 넣으면 지운다.
  Future<void> saveSetting(String key, Object? value) async {
    final s = await _loadSettings();
    if (value == null) {
      s.remove(key);
    } else {
      s[key] = value;
    }
    await _settingsFile.writeAsString(jsonEncode(s), flush: true);
  }

  /// 'yyyyMMdd-HHmmss-SSS' (현지 시각).
  static String idFor(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}${two(t.month)}${two(t.day)}-'
        '${two(t.hour)}${two(t.minute)}${two(t.second)}-'
        '${t.millisecond.toString().padLeft(3, '0')}';
  }
}
