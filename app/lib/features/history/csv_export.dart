import '../../core/reading.dart';
import '../analysis/zones.dart';

/// 측정 기록을 CSV로 (엑셀 호환을 위해 UTF-8 BOM, CRLF).
/// 한 행이 측정 1회이고, 지표마다 열이 하나다.
String buildReadingsCsv(
  List<Reading> readings, {
  Map<String, int> sessionOf = const {},
}) {
  final keys = <String>{for (final r in readings) ...r.metrics.keys}.toList()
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
  for (final r in readings) {
    lines.add([
      r.id,
      _iso(r.takenAt),
      r.dayKey,
      r.slot.name,
      sessionOf[r.id]?.toString() ?? '',
      r.quality.toStringAsFixed(3),
      for (final k in contextKeys) r.flag(k) ? '1' : '0',
      r.engineVersion,
      for (final k in keys) _num(r.metrics[k]),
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
