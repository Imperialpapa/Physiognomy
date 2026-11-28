String _two(int v) => v.toString().padLeft(2, '0');

String formatMd(DateTime t) => '${t.month}/${t.day}';
String formatHm(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';
String formatHms(DateTime t) => '${formatHm(t)}:${_two(t.second)}';
String formatDateTime(DateTime t) =>
    '${t.year}.${_two(t.month)}.${_two(t.day)} ${formatHms(t)}';

bool _isPercent(String key) =>
    key.endsWith('.shine') || key == 'light.clip' || key == 'light.lrRel';

/// 지표 값 표기.
String formatMetric(String key, double? v) {
  if (v == null || !v.isFinite) return '—';
  if (_isPercent(key)) return '${(v * 100).toStringAsFixed(1)}%';
  if (key == 'shape.mouthAngle') return v.toStringAsFixed(1);
  if (key.startsWith('shape.')) return v.toStringAsFixed(3);
  if (key.startsWith('prob.')) return v.toStringAsFixed(2);
  if (key.startsWith('pose.')) return v.toStringAsFixed(1);
  if (key == 'light.iso' || key == 'light.sideN') return v.toStringAsFixed(0);
  if (key == 'light.warmth') return v.toStringAsFixed(3);
  if (key.startsWith('light.bg') ||
      key.startsWith('light.side') ||
      key == 'light.frameY') {
    return v.toStringAsFixed(1);
  }
  return v.toStringAsFixed(2);
}

/// 부호 있는 차이 표기 (비율 지표는 %p).
String formatDelta(String key, double? v) {
  if (v == null || !v.isFinite) return '—';
  final sign = v > 0 ? '+' : (v < 0 ? '−' : '±');
  return '$sign${formatMetric(key, v.abs())}';
}
