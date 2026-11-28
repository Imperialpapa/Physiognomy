import 'dart:math' as math;

import '../../core/reading.dart';
import '../analysis/exposure.dart';
import 'baseline.dart';
import 'interpretation.dart';
import 'rules.dart';
import 'templates.dart';

// 규칙 엔진 (설계서 6.1절). 기기 안에서, 같은 입력에 같은 결과를 낸다.
//
// 판정은 얼굴 측정값만으로 낸다. 대화에서 받은 답변([context])은 문장을 다듬는 데만 쓴다.
// 답변이 판정에 들어가면 사용자가 한 말을 되돌려 주는 셈이 되고, 얼굴 신호가 실제로
// 맞는지 나중에 검증할 수 없게 된다 (설계서 10.4절).

/// [reading]을 [history](다른 측정들)에 비춰 풀이한다.
///
/// 같은 날 같은 시간대에 여러 번 쟀으면 그 측정들의 중앙값을 오늘 값으로 쓴다.
Interpretation interpret({
  required Reading reading,
  required List<Reading> history,
  Map<String, Object?> context = const {},
  RuleParams params = RuleParams.defaults,
  DateTime? now,
}) {
  // 엔진 버전이 다르면 지표 정의가 달라 비교할 수 없다 (설계서 10.3절).
  final others = [
    for (final r in history)
      if (r.id != reading.id && r.engineVersion == reading.engineVersion) r,
  ];
  bool sameGroup(Reading r) =>
      r.dayKey == reading.dayKey &&
      r.slot == reading.slot &&
      r.flag('ringLight') == reading.flag('ringLight') &&
      r.flag('makeup') == reading.flag('makeup') &&
      r.quality >= params.minQuality;
  final group = [reading, ...others.where(sameGroup)];
  final groupIds = {for (final r in group) r.id};
  final current = DayPoint.of(group);

  final points = dayPoints([
    for (final r in others)
      if (!groupIds.contains(r.id) && baselineEligible(r, params)) r,
  ]);
  final baseline =
      Baseline.build(current: current, points: points, params: params);
  final ref = pickFlowRef(current, points);

  final palaces = <PalaceReading>[];
  var missing = 0;
  if (!baseline.isEmpty) {
    for (final def in palaceDefs) {
      final stateZ = <String, double>{};
      final flowZ = <String, double>{};
      for (final s in kColorStats) {
        final key = '${def.id}.$s';
        final cur = current.features[key];
        if (cur == null) continue;
        final z = baseline.z(key, cur);
        if (z != null) stateZ[s] = z;
        final refValue = ref?.point.features[key];
        final sigma = baseline.sigma[key];
        if (refValue != null && sigma != null && sigma > 0) {
          flowZ[s] = (cur - refValue) / (math.sqrt2 * sigma);
        }
      }
      final zL = stateZ['dL'];
      if (zL == null) {
        missing++;
        continue;
      }
      final color = judgeColor(
        zL: zL,
        za: stateZ['da'] ?? 0,
        zb: stateZ['db'] ?? 0,
        zUnif: stateZ['unif'] ?? 0,
        params: params,
      );
      palaces.add(PalaceReading(
        palace: def.id,
        color: color,
        score: params.scoreOf(color),
        stateZ: stateZ,
        flowZ: flowZ,
      ));
    }
  }

  // 기색 지수: 궁별 점수(−2~+2)의 가중 평균을 0~100으로. 빠진 궁은 가중치를 다시 나눈다.
  double? weighted(double? Function(PalaceReading p) value) {
    var wsum = 0.0;
    var sum = 0.0;
    for (final p in palaces) {
      final v = value(p);
      final w = params.palaceWeights[p.palace] ?? 0;
      if (v == null || w <= 0) continue;
      wsum += w;
      sum += w * v;
    }
    return wsum > 0 ? sum / wsum : null;
  }

  final meanScore = weighted((p) => p.score);
  final index = meanScore == null
      ? null
      : (50 + 25 * meanScore).round().clamp(0, 100).toInt();
  final flowScore = ref == null ? null : weighted((p) => p.flowZ['dL']);

  final domainScores = <String, double>{};
  for (final d in Domain.values) {
    final weights = params.domainWeights[d.name] ?? const <String, double>{};
    var wsum = 0.0;
    var sum = 0.0;
    for (final p in palaces) {
      final w = weights[p.palace] ?? 0;
      if (w <= 0) continue;
      wsum += w;
      sum += w * p.score;
    }
    if (wsum > 0) domainScores[d.name] = sum / wsum;
  }

  // 얼굴 전체의 색 변화: 기록만 한다. 아래의 판정·지수·문장에는 들어가지 않는다.
  GlobalReading? global;
  final globalValues = <String, double>{};
  final globalState = <String, double>{};
  final globalFlow = <String, double>{};
  for (final s in kGlobalStats) {
    final key = 'face.$s';
    final cur = current.features[key];
    if (cur == null) continue;
    final name = s.substring(1); // gL → L
    globalValues[name] = cur;
    final z = baseline.z(key, cur);
    if (z != null) globalState[name] = z;
    final refValue = ref?.point.features[key];
    final sigma = baseline.sigma[key];
    if (refValue != null && sigma != null && sigma > 0) {
      globalFlow[name] = (cur - refValue) / (math.sqrt2 * sigma);
    }
  }
  if (globalValues.isNotEmpty) {
    global = GlobalReading(
      values: globalValues,
      stateZ: globalState,
      flowZ: globalFlow,
      normVersion: kExposureNormVersion,
    );
  }

  final stage = baseline.isEmpty
      ? ReadingStage.first
      : (baseline.days < params.maturityDays
          ? ReadingStage.early
          : ReadingStage.full);
  final makeup = reading.flag('makeup');
  final confidence = baseline.isEmpty
      ? 0.0
      : (current.quality *
              baseline.typeWeight *
              (0.4 + 0.6 * baseline.maturity(params)) *
              (makeup ? 0.5 : 1.0))
          .clamp(0.0, 1.0)
          .toDouble();

  final composed = composeText(
    stage: stage,
    palaces: palaces,
    index: index,
    flowScore: flowScore,
    ref: ref,
    domainScores: domainScores,
    baselineDays: baseline.days,
    baselineSameSlot: baseline.isEmpty || baseline.sameSlot,
    quality: current.quality,
    makeup: makeup,
    missingPalaces: missing,
    seed: '${reading.dayKey}|${reading.slot.name}',
    context: context,
    params: params,
  );

  return Interpretation(
    readingId: reading.id,
    readingIds: current.readingIds,
    createdAt: now ?? DateTime.now(),
    dayKey: reading.dayKey,
    slot: reading.slot,
    engineVersion: reading.engineVersion,
    ruleVersion: kRuleVersion,
    paramsVersion: params.version,
    stage: stage,
    baselineDays: baseline.days,
    baselineSameSlot: baseline.sameSlot,
    refType: ref?.type,
    refDayKey: ref?.point.dayKey,
    refSlot: ref?.point.slot,
    gapDays: ref?.gapDays,
    quality: current.quality,
    confidence: confidence,
    palaces: palaces,
    index: index,
    flowScore: flowScore,
    global: global,
    domainScores: domainScores,
    text: composed.text,
    templateIds: composed.templateIds,
    contextUsed: composed.contextUsed,
  );
}
