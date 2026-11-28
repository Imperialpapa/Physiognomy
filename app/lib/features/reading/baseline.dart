import 'dart:math' as math;

import '../../core/reading.dart';
import '../../core/stats.dart';
import '../analysis/exposure.dart';
import '../timeline/slot_clock.dart';
import 'rules.dart';

// 개인 기준선과 z-점수 (설계서 5.1절), 비교 대상 선택 (3.3절).
//
// 한 자리에서 여러 번 잰 측정이 기준선을 휩쓸지 않도록, 먼저 "날짜 × 시간대" 한 점으로
// 접은 뒤(그날 측정들의 중앙값) 그 점들로 기준선을 만든다.

/// 'yyyy-MM-dd' 두 운세일 사이의 날 수 (to − from). 형식이 깨졌으면 0.
int daysBetween(String fromDayKey, String toDayKey) {
  DateTime? parse(String k) {
    final p = k.split('-');
    if (p.length != 3) return null;
    final y = int.tryParse(p[0]);
    final m = int.tryParse(p[1]);
    final d = int.tryParse(p[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime.utc(y, m, d);
  }

  final a = parse(fromDayKey);
  final b = parse(toDayKey);
  if (a == null || b == null) return 0;
  return b.difference(a).inDays;
}

/// 궁별 특징값: '궁id.통계' → 값. 좌우 부위는 평균한다.
Map<String, double> palaceFeatures(Map<String, double> metrics) {
  final out = <String, double>{};
  for (final p in palaceDefs) {
    for (final s in kColorStats) {
      final vs = <double>[for (final z in p.zones) ?metrics['$z.$s']];
      if (vs.isNotEmpty) out['${p.id}.$s'] = mean(vs);
    }
  }
  return out;
}

/// 얼굴 전체 특징의 통계 이름: 노출 보정한 L*, a*, b* (exposure.dart).
const kGlobalStats = <String>['gL', 'ga', 'gb'];

/// 얼굴 전체 특징의 기본 산포와 하한 (초기 추정).
///
/// 지금은 기록만 하고 판정에 쓰지 않으므로 [RuleParams]에 넣지 않았다. 판정에 넣을 때
/// 실제 기록의 분포로 고쳐서 RuleParams로 옮기고 숫자 버전을 올린다 (설계서 10.4절).
const kGlobalPriorSigma = <String, double>{'gL': 1.2, 'ga': 0.5, 'gb': 0.5};
const kGlobalSigmaFloor = <String, double>{'gL': 0.5, 'ga': 0.2, 'gb': 0.25};

/// 얼굴 전체 특징값: 'face.gL', 'face.ga', 'face.gb'. 배경 기준이 없는 측정이면 빈 맵.
Map<String, double> globalFeatures(Map<String, double> metrics) {
  final n = normalizedFace(metrics);
  return {
    if (n[kFaceLn] != null) 'face.gL': n[kFaceLn]!,
    if (n[kFaceAn] != null) 'face.ga': n[kFaceAn]!,
    if (n[kFaceBn] != null) 'face.gb': n[kFaceBn]!,
  };
}

/// 같은 날 같은 시간대(같은 조명 조건)의 측정을 하나로 접은 점.
class DayPoint {
  const DayPoint({
    required this.dayKey,
    required this.slot,
    required this.ringLight,
    required this.features,
    required this.quality,
    required this.readingIds,
    required this.lastTakenAt,
  });

  factory DayPoint.of(List<Reading> readings) {
    final sorted = List<Reading>.of(readings)
      ..sort((a, b) => a.takenAt.compareTo(b.takenAt));
    final per = [
      for (final r in sorted)
        {...palaceFeatures(r.metrics), ...globalFeatures(r.metrics)},
    ];
    final keys = <String>{for (final f in per) ...f.keys};
    return DayPoint(
      dayKey: sorted.last.dayKey,
      slot: sorted.last.slot,
      ringLight: sorted.last.flag('ringLight'),
      features: {
        for (final k in keys) k: median([for (final f in per) ?f[k]]),
      },
      quality: median([for (final r in sorted) r.quality]),
      readingIds: [for (final r in sorted) r.id],
      lastTakenAt: sorted.last.takenAt,
    );
  }

  final String dayKey;
  final Slot slot;
  final bool ringLight;

  /// 궁별 특징값과 얼굴 전체 특징값의 중앙값.
  final Map<String, double> features;
  final double quality;
  final List<String> readingIds;
  final DateTime lastTakenAt;
}

/// 측정을 날짜 × 시간대 × 링라이트 여부로 접는다 (시간순).
List<DayPoint> dayPoints(Iterable<Reading> readings) {
  final groups = <String, List<Reading>>{};
  for (final r in readings) {
    groups
        .putIfAbsent(
            '${r.dayKey}|${r.slot.name}|${r.flag('ringLight')}', () => [])
        .add(r);
  }
  return [for (final g in groups.values) DayPoint.of(g)]
    ..sort((a, b) => a.lastTakenAt.compareTo(b.lastTakenAt));
}

/// 기준선에 넣을 수 있는 측정인지: 품질이 충분하고 화장하지 않았다 (설계서 4.1절).
bool baselineEligible(Reading r, RuleParams params) =>
    r.quality >= params.minQuality && !r.flag('makeup');

class Baseline {
  const Baseline({
    required this.center,
    required this.sigma,
    required this.points,
    required this.days,
    required this.sameSlot,
  });

  static const empty =
      Baseline(center: {}, sigma: {}, points: 0, days: 0, sameSlot: false);

  /// 같은 시간대·같은 조명 기록이 이만큼 있으면 그것만 쓴다.
  static const int minPreferred = 3;

  final Map<String, double> center;
  final Map<String, double> sigma;

  /// 기준선에 쓴 점의 수와 날 수.
  final int points;
  final int days;

  /// 기준선이 모두 같은 시간대 기록인지.
  final bool sameSlot;

  bool get isEmpty => points == 0;

  /// 비교 유형 가중치 (설계서 5.2절: 같은 시간대 0.9, 다른 시간대 0.7).
  double get typeWeight => sameSlot ? 0.9 : 0.7;

  double maturity(RuleParams params) =>
      math.min(days / params.maturityDays, 1.0);

  /// 기준선 대비 표준화 변화량. 기준선에 없는 특징이면 null.
  double? z(String feature, double value) {
    final c = center[feature];
    final s = sigma[feature];
    if (c == null || s == null || s <= 0) return null;
    return (value - c) / s;
  }

  /// [current]보다 앞선 날의 점들로 기준선을 만든다.
  ///
  /// 산포는 개인 기록과 기본값을 섞는다 (설계서 3.2절과 같은 방식):
  /// σ² = (n·s² + k·σ₀²) / (n + k). 기록이 적을 때는 기본값이, 쌓이면 본인 값이 이긴다.
  static Baseline build({
    required DayPoint current,
    required List<DayPoint> points,
    RuleParams params = RuleParams.defaults,
  }) {
    var cands = [
      for (final p in points)
        if (p.dayKey.compareTo(current.dayKey) < 0 &&
            daysBetween(p.dayKey, current.dayKey) <= params.maxBaselineAgeDays)
          p,
    ]..sort((a, b) => a.lastTakenAt.compareTo(b.lastTakenAt));

    final same = cands.where((p) => p.slot == current.slot).toList();
    if (same.length >= minPreferred) cands = same;
    final light = cands.where((p) => p.ringLight == current.ringLight).toList();
    if (light.length >= minPreferred) cands = light;
    if (cands.length > params.baselineWindow) {
      cands = cands.sublist(cands.length - params.baselineWindow);
    }
    if (cands.isEmpty) return empty;

    final keys = <String>{for (final p in cands) ...p.features.keys};
    final center = <String, double>{};
    final sigma = <String, double>{};
    for (final k in keys) {
      final vs = <double>[for (final p in cands) ?p.features[k]];
      if (vs.isEmpty) continue;
      center[k] = median(vs);
      final stat = k.substring(k.indexOf('.') + 1);
      final prior =
          params.priorSigma[stat] ?? kGlobalPriorSigma[stat] ?? 1.0;
      final floor =
          params.sigmaFloor[stat] ?? kGlobalSigmaFloor[stat] ?? 0.0;
      final n = vs.length;
      final s = n >= 5 ? robustSd(vs) : (n >= 2 ? sampleSd(vs) : double.nan);
      final variance = s.isFinite
          ? (n * s * s + params.priorStrength * prior * prior) /
              (n + params.priorStrength)
          : prior * prior;
      sigma[k] = math.max(math.sqrt(variance), floor);
    }
    return Baseline(
      center: center,
      sigma: sigma,
      points: cands.length,
      days: {for (final p in cands) p.dayKey}.length,
      sameSlot: cands.every((p) => p.slot == current.slot),
    );
  }
}

enum RefType {
  /// 오늘 앞선 시간대와 비교.
  intraday,

  /// 같은 시간대의 지난 기록과 비교.
  sameSlot,

  /// 다른 시간대의 지난 기록과 비교.
  crossSlot;

  static RefType? fromName(String? name) {
    for (final t in RefType.values) {
      if (t.name == name) return t;
    }
    return null;
  }
}

class FlowRef {
  const FlowRef(this.point, this.type, this.gapDays);

  final DayPoint point;
  final RefType type;
  final int gapDays;
}

/// 흐름을 견줄 비교 대상 (설계서 3.3절). 90일 안에 없으면 null.
FlowRef? pickFlowRef(DayPoint current, List<DayPoint> points) {
  DayPoint? latest(Iterable<DayPoint> ps) {
    DayPoint? best;
    for (final p in ps) {
      if (best == null || p.lastTakenAt.isAfter(best.lastTakenAt)) best = p;
    }
    return best;
  }

  final today = latest(points.where((p) =>
      p.dayKey == current.dayKey && p.slot.index < current.slot.index));
  if (today != null) return FlowRef(today, RefType.intraday, 0);

  final recent = points
      .where((p) =>
          p.dayKey.compareTo(current.dayKey) < 0 &&
          daysBetween(p.dayKey, current.dayKey) <= 90)
      .toList();
  final sameSlot = latest(recent.where((p) => p.slot == current.slot));
  if (sameSlot != null) {
    return FlowRef(sameSlot, RefType.sameSlot,
        daysBetween(sameSlot.dayKey, current.dayKey));
  }
  final any = latest(recent);
  if (any != null) {
    return FlowRef(
        any, RefType.crossSlot, daysBetween(any.dayKey, current.dayKey));
  }
  return null;
}
