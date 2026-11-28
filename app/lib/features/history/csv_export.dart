import '../../core/reading.dart';
import '../analysis/exposure.dart';
import '../analysis/zones.dart';

/// 측정 기록을 CSV로 (엑셀 호환을 위해 UTF-8 BOM, CRLF).
/// 한 행이 측정 1회이고, 지표마다 열이 하나다.
String buildReadingsCsv(
  List<Reading> readings, {
  Map<String, int> sessionOf = const {},
}) {
  // 계산 지표(노출 보정한 얼굴 색)도 함께 내보낸다.
  final values = [for (final r in readings) withDerivedMetrics(r.metrics)];
  final keys = <String>{for (final v in values) ...v.keys}.toList()
    ..sort(compareMetricKeys);
  const contextKeys = ['ringLight', 'glasses', 'makeup', 'bangs'];
  final header = [
    'id',
    'takenAt',
    'dayKey',
    'slot',
    'session',
    'quality',
    ...contextKeys,
    'engine',
    ...keys,
  ];
  final lines = <String>[header.join(',')];
  for (var i = 0; i < readings.length; i++) {
    final r = readings[i];
    lines.add([
      r.id,
      _iso(r.takenAt),
      r.dayKey,
      r.slot.name,
      sessionOf[r.id]?.toString() ?? '',
      r.quality.toStringAsFixed(3),
      for (final k in contextKeys) r.flag(k) ? '1' : '0',
      r.engineVersion,
      for (final k in keys) _num(values[i][k]),
    ].join(','));
  }
  return '﻿${lines.join('\r\n')}\r\n';
}

String _num(double? v) {
  if (v == null || !v.isFinite) return '';
  return v.toStringAsFixed(4);
}

String _iso(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} '
      '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
}
