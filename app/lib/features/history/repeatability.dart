import '../../core/reading.dart';
import '../../core/stats.dart';
import '../analysis/exposure.dart';
import '../analysis/zones.dart';
import '../timeline/slot_clock.dart';

// 반복성 검증 (설계서 12장).
//
// - 측정 간 변동: 같은 세션(연속 측정, 간격 15분 이내) 안에서의 합동 표준편차.
// - 일간 변동: 같은 슬롯에서 날짜별 대푯값(그날 측정의 중앙값)의 합동 표준편차.
//   시간대 차이가 섞이지 않도록 슬롯별로 따로 계산해 합친다.
//
// 판정 기준은 지표 종류마다 다르다.
// - 기색(색) 지표: 날마다 변하는 신호이므로 "측정 간 변동 ≤ 일간 변동의 1/3".
// - 형태 지표: 설계서 3.4절대로 월 단위로 쓰는 장기 지표라 일간 변화가 거의 없어야 정상이다.
//   그러면 일간 변동도 잡음뿐이라 비율이 1 근처로 나오므로, 측정 간 변동 자체의 크기를 본다.
// - 조명·자세·표정 확률: 측정 조건이므로 판정하지 않고 참고로만 보여 준다.

const double kPassRatio = 1 / 3;
const double kBorderlineRatio = 0.5;
const Duration kSessionGap = Duration(minutes: 15);

/// 형태 지표 정밀도 기준 (초기안): 측정 간 변동계수.
const double kShapeCvPass = 0.02;
const double kShapeCvBorderline = 0.03;

/// 평균이 0 근처라 변동계수가 의미 없는 형태 지표는 절대값으로 본다: (통과, 경계).
const Map<String, (double, double)> kAbsolutePrecision = {
  'shape.mouthAngle': (1.0, 1.5), // 도
};

enum RepeatCriterion {
  /// 측정 간 ÷ 일간 ≤ 1/3.
  ratio,

  /// 측정 간 변동계수(또는 절대값)가 작아야 한다.
  precision,

  /// 측정 조건: 판정하지 않는다.
  condition,
}

RepeatCriterion criterionOf(String metric) {
  if (metric.startsWith('shape.')) return RepeatCriterion.precision;
  if (metric.startsWith('light.') ||
      metric.startsWith('pose.') ||
      metric.startsWith('prob.')) {
    return RepeatCriterion.condition;
  }
  return RepeatCriterion.ratio;
}

class Session {
  Session(this.index, this.readings);

  /// 1부터 시작하는 시간순 번호.
  final int index;
  final List<Reading> readings;

  DateTime get start => readings.first.takenAt;
  DateTime get end => readings.last.takenAt;
}

/// 시간순으로 정렬해, 직전 측정과 [maxGap] 이내면 같은 세션으로 묶는다.
List<Session> groupSessions(
  List<Reading> readings, {
  Duration maxGap = kSessionGap,
}) {
  final sorted = List<Reading>.of(readings)
    ..sort((a, b) => a.takenAt.compareTo(b.takenAt));
  final sessions = <Session>[];
  List<Reading>? cur;
  for (final r in sorted) {
    if (cur != null && r.takenAt.difference(cur.last.takenAt) <= maxGap) {
      cur.add(r);
    } else {
      cur = [r];
      sessions.add(Session(sessions.length + 1, cur));
    }
  }
  return sessions;
}

enum RepeatVerdict { pass, borderline, fail, insufficient, info }

class MetricRepeatability {
  const MetricRepeatability({
    required this.metric,
    required this.mean,
    required this.withinSd,
    required this.withinDf,
    required this.dayToDaySd,
    required this.dayDf,
    required this.burstSd,
    required this.n,
  });

  final String metric;

  /// 전체 측정의 평균 (변동계수 계산용).
  final double mean;

  /// 측정 간 (같은 세션) 합동 표준편차와 자유도.
  final double withinSd;
  final int withinDf;

  /// 일간 (같은 슬롯, 날짜별 대푯값) 합동 표준편차와 자유도.
  final double dayToDaySd;
  final int dayDf;

  /// 프레임 간 표준편차의 중앙값 (측정 한 번 안의 잡음).
  final double burstSd;

  /// 이 지표가 있는 측정 수.
  final int n;

  RepeatCriterion get criterion => criterionOf(metric);

  /// 측정 간 ÷ 일간.
  double get ratio =>
      withinSd.isFinite && dayToDaySd.isFinite && dayToDaySd > 0
          ? withinSd / dayToDaySd
          : double.nan;

  /// 정밀도를 변동계수 대신 절대값(측정 간 표준편차)으로 보는 지표인지.
  bool get isAbsolutePrecision => kAbsolutePrecision.containsKey(metric);

  /// 측정 간 변동계수, 또는 절대값 기준 지표면 측정 간 표준편차.
  double get precision {
    if (isAbsolutePrecision) return withinSd;
    return withinSd.isFinite && mean.isFinite && mean.abs() > 1e-9
        ? withinSd / mean.abs()
        : double.nan;
  }

  /// 판정에 쓰는 값 (정밀도 기준이면 [precision], 아니면 [ratio]).
  double get score =>
      criterion == RepeatCriterion.precision ? precision : ratio;

  RepeatVerdict get verdict {
    switch (criterion) {
      case RepeatCriterion.condition:
        return RepeatVerdict.info;
      case RepeatCriterion.precision:
        // 형태 지표는 연속 측정 세션만 있으면 된다 (일간 변동 불필요).
        if (withinDf < 2 || !precision.isFinite) {
          return RepeatVerdict.insufficient;
        }
        final (pass, borderline) =
            kAbsolutePrecision[metric] ?? (kShapeCvPass, kShapeCvBorderline);
        if (precision <= pass) return RepeatVerdict.pass;
        if (precision <= borderline) return RepeatVerdict.borderline;
        return RepeatVerdict.fail;
      case RepeatCriterion.ratio:
        if (withinDf < 2 || dayDf < 2 || !ratio.isFinite) {
          return RepeatVerdict.insufficient;
        }
        if (ratio <= kPassRatio) return RepeatVerdict.pass;
        if (ratio <= kBorderlineRatio) return RepeatVerdict.borderline;
        return RepeatVerdict.fail;
    }
  }
}

class RepeatabilityReport {
  const RepeatabilityReport({
    required this.readings,
    required this.sessions,
    required this.repeatSessions,
    required this.daysPerSlot,
    required this.metrics,
  });

  final int readings;
  final int sessions;

  /// 2회 이상 연속 측정한 세션 수.
  final int repeatSessions;

  /// 슬롯별 측정 일수.
  final Map<Slot, int> daysPerSlot;
  final List<MetricRepeatability> metrics;

  Iterable<MetricRepeatability> get keyResults {
    final keys = keyMetrics.toSet();
    return metrics.where((m) => keys.contains(m.metric));
  }

  /// 주요 지표 중 한 판정 기준에 속하는 것들.
  List<MetricRepeatability> keyResultsFor(RepeatCriterion c) =>
      keyResults.where((m) => m.criterion == c).toList();
}

RepeatabilityReport computeRepeatability(
  List<Reading> readings, {
  Iterable<String>? metrics,
  Duration maxGap = kSessionGap,
}) {
  final sessions = groupSessions(readings, maxGap: maxGap);
  final byDaySlot = <String, List<Reading>>{};
  for (final r in readings) {
    byDaySlot.putIfAbsent('${r.slot.name}|${r.dayKey}', () => []).add(r);
  }
  final daysPerSlot = <Slot, int>{};
  for (final rs in byDaySlot.values) {
    daysPerSlot.update(rs.first.slot, (v) => v + 1, ifAbsent: () => 1);
  }

  // 저장된 지표에 계산 지표(노출 보정한 얼굴 색)를 더해서 본다. 계산 지표는 재료만 있으면
  // 지난 측정에도 생기므로, 계산식을 고친 뒤에도 같은 기록으로 다시 판정할 수 있다.
  final values = <String, Map<String, double>>{
    for (final r in readings) r.id: withDerivedMetrics(r.metrics),
  };
  double? value(Reading r, String m) => values[r.id]?[m];

  final keys = (metrics ??
          <String>{for (final v in values.values) ...v.keys})
      .toList()
    ..sort(compareMetricKeys);

  final results = <MetricRepeatability>[];
  for (final m in keys) {
    final within = pooledWithinSd([
      for (final s in sessions) [for (final r in s.readings) ?value(r, m)],
    ]);

    final perSlot = <Slot, List<double>>{};
    for (final rs in byDaySlot.values) {
      final vs = [for (final r in rs) ?value(r, m)];
      if (vs.isEmpty) continue;
      perSlot.putIfAbsent(rs.first.slot, () => []).add(median(vs));
    }
    final day = pooledWithinSd(perSlot.values);

    // 계산 지표에는 프레임 간 편차가 없다 (측정 1회의 대푯값에서 계산하므로).
    final bursts = [for (final r in readings) ?r.spread[m]];
    final all = [for (final r in readings) ?value(r, m)];

    results.add(MetricRepeatability(
      metric: m,
      mean: mean(all),
      withinSd: within.sd,
      withinDf: within.df,
      dayToDaySd: day.sd,
      dayDf: day.df,
      burstSd: bursts.isEmpty ? double.nan : median(bursts),
      n: all.length,
    ));
  }

  return RepeatabilityReport(
    readings: readings.length,
    sessions: sessions.length,
    repeatSessions: sessions.where((s) => s.readings.length >= 2).length,
    daysPerSlot: daysPerSlot,
    metrics: results,
  );
}
