import 'dart:math' as math;

import 'package:gisaek/core/reading.dart';
import 'package:gisaek/core/reading_store.dart';
import 'package:gisaek/features/analysis/engine.dart';
import 'package:gisaek/features/analysis/zones.dart';
import 'package:gisaek/features/timeline/slot_clock.dart';

// 풀이·질문·학습 테스트용 측정 기록.

const clock = SlotClock();

/// 모든 부위의 색 지표를 채운 측정값. [jitter]로 날마다 조금씩 다른 값을 만든다.
Map<String, double> faceMetrics({
  double jitter = 0,
  Map<String, double> overrides = const {},
}) {
  final m = <String, double>{};
  for (final z in zoneDefs) {
    m['${z.id}.dL'] = jitter;
    m['${z.id}.da'] = jitter / 2;
    m['${z.id}.db'] = -jitter / 2;
    m['${z.id}.unif'] = 1.0 + jitter / 10;
  }
  m.addAll(overrides);
  return m;
}

/// 얼굴 전체 색과 얼굴 양옆 배경. [gain]은 카메라 노출 배수(빛 양)다: 얼굴과 배경에
/// 똑같이 걸리므로, 노출 보정을 거치면 [gain]이 달라도 같은 값이 나와야 한다.
Map<String, double> globalMetrics({
  double l = 55,
  double a = 15,
  double b = 20,
  double bgL = 60,
  double gain = 1,
}) {
  final s = math.pow(gain, 1 / 3).toDouble();
  // 회색 배경의 L* → 8비트 sRGB
  final y = math.pow(((bgL + 16) * s) / 116, 3).toDouble();
  final v =
      255 * (y <= 0.0031308 ? 12.92 * y : 1.055 * math.pow(y, 1 / 2.4) - 0.055);
  return {
    'face.L': (l + 16) * s - 16,
    'face.a': a * s,
    'face.b': b * s,
    'light.sideR': v,
    'light.sideG': v,
    'light.sideB': v,
    'light.sideSd': 1.5,
    'light.sideN': 400,
  };
}

Reading readingAt(
  DateTime t, {
  Map<String, double>? metrics,
  double quality = 0.9,
  Map<String, Object?> context = const {},
  String engineVersion = kEngineVersion,
}) =>
    Reading(
      id: ReadingStore.idFor(t),
      takenAt: t,
      tzOffsetMin: 540,
      dayKey: clock.dayKeyOf(t),
      slot: clock.slotOf(t),
      engineVersion: engineVersion,
      quality: quality,
      metrics: metrics ?? faceMetrics(),
      context: context,
    );

const _jitters = [-0.1, 0.05, 0.1, -0.05, 0.0, 0.1, -0.1, 0.05, 0.0, -0.05];

/// 2026-11-10부터 [days]일 동안 매일 아침 07:30에 잰 기록.
List<Reading> morningHistory(int days) => [
      for (var d = 0; d < days; d++)
        readingAt(
          DateTime(2026, 11, 10 + d, 7, 30),
          metrics: faceMetrics(jitter: _jitters[d % _jitters.length]),
        ),
    ];
