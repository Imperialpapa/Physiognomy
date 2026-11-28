import '../../core/stats.dart';
import '../dialogue/answer.dart';
import '../dialogue/questions.dart';
import '../reading/interpretation.dart';
import '../reading/rules.dart';

// 학습 데이터 (설계서 10.4절). 풀이(특징)와 답변(라벨·상황)을 날짜로 잇는다.
//
// 한 행 = 하루. 특징은 그날 가장 이른 시간대의 풀이에서 가져온다: 아침 얼굴이 그날 하루를
// 얼마나 내다보는지를 보려는 것이라, 하루가 지난 뒤(저녁)의 얼굴은 되도록 쓰지 않는다.
// 지금은 모으고 내보내고 상관을 재는 데까지만 한다. 가중치 조정은 데이터가 쌓인 뒤에 붙인다.

/// 상관을 보여 주기 시작하는 날 수, 의미를 두기 시작하는 날 수.
const int kMinDaysForCorrelation = 8;
const int kDaysForMeaningfulCorrelation = 30;

class LabeledDay {
  const LabeledDay({
    required this.dayKey,
    this.features,
    this.rating,
    this.good = const [],
    this.bad = const [],
    this.domainsAnswered = false,
    this.lagDays = 0,
    this.exposed = false,
    this.context = const {},
  });

  final String dayKey;

  /// 그날의 풀이 (특징). 풀이 없이 라벨만 있는 날이면 null.
  final Interpretation? features;

  /// 하루 평가 1~5.
  final int? rating;

  /// 좋은 일·힘든 일이 있었던 분야 id.
  final List<String> good;
  final List<String> bad;
  final bool domainsAnswered;

  /// 라벨을 며칠 뒤에 받았는지, 그날의 풀이를 본 뒤였는지.
  final int lagDays;
  final bool exposed;

  /// 그날의 상황 답변 (수면·음주·컨디션).
  final Map<String, Object?> context;

  /// 분야별 사건: 좋은 일 +1, 힘든 일 −1, 둘 다거나 없으면 0. 답하지 않았으면 null.
  int? event(Domain d) {
    if (!domainsAnswered) return null;
    return (good.contains(d.name) ? 1 : 0) - (bad.contains(d.name) ? 1 : 0);
  }
}

/// 그날의 특징으로 쓸 풀이: 기준선이 있는 풀이 중 가장 이른 시간대, 그 안에서는 가장 나중 것
/// (같은 시간대에 여러 번 쟀으면 나중 풀이가 더 많은 측정을 모은 것이다).
Interpretation? featureOf(Iterable<Interpretation> dayInterpretations) {
  Interpretation? best;
  for (final i in dayInterpretations) {
    if (i.stage == ReadingStage.first) continue;
    if (best == null ||
        i.slot.index < best.slot.index ||
        (i.slot == best.slot && i.createdAt.isAfter(best.createdAt))) {
      best = i;
    }
  }
  return best;
}

/// 라벨이 하나라도 붙은 날들 (날짜순).
List<LabeledDay> buildDataset({
  required List<Interpretation> interpretations,
  required List<Answer> answers,
}) {
  final byDay = <String, List<Interpretation>>{};
  for (final i in interpretations) {
    byDay.putIfAbsent(i.dayKey, () => []).add(i);
  }

  Answer? latest(String questionId, String day) {
    Answer? best;
    for (final a in answers) {
      if (a.questionId != questionId || a.targetDay != day || a.skipped) {
        continue;
      }
      if (best == null || a.askedAt.isAfter(best.askedAt)) best = a;
    }
    return best;
  }

  final days = <String>{
    for (final a in answers)
      if (a.kind == AnswerKind.retro && !a.skipped) a.targetDay,
  }.toList()
    ..sort();

  return [
    for (final day in days)
      () {
        final rating = latest(QuestionIds.retroRating, day);
        final domains = latest(QuestionIds.retroDomains, day);
        final first = rating ?? domains!;
        final r = rating?.value['rating'];
        return LabeledDay(
          dayKey: day,
          features: featureOf(byDay[day] ?? const []),
          rating: r is num && r >= 1 && r <= 5 ? r.toInt() : null,
          good: cleanDomains(domains?.value['good']),
          bad: cleanDomains(domains?.value['bad']),
          domainsAnswered: domains != null,
          lagDays: first.lagDays,
          exposed: first.exposed,
          context: contextFor(day, answers),
        );
      }(),
  ];
}

class LearningStats {
  const LearningStats({
    required this.labeledDays,
    required this.pairedDays,
    required this.indexVsRating,
  });

  /// 라벨이 붙은 날 수.
  final int labeledDays;

  /// 기색 지수와 하루 평가가 모두 있는 날 수.
  final int pairedDays;

  /// 기색 지수와 하루 평가의 스피어만 상관. 날이 모자라면 NaN.
  final double indexVsRating;
}

LearningStats learningStats(List<LabeledDay> dataset) {
  final xs = <double>[];
  final ys = <double>[];
  for (final d in dataset) {
    final index = d.features?.index;
    final rating = d.rating;
    if (index == null || rating == null) continue;
    xs.add(index.toDouble());
    ys.add(rating.toDouble());
  }
  return LearningStats(
    labeledDays: dataset.length,
    pairedDays: xs.length,
    indexVsRating:
        xs.length >= kMinDaysForCorrelation ? spearman(xs, ys) : double.nan,
  );
}

/// 학습 데이터를 CSV로 (엑셀 호환을 위해 UTF-8 BOM, CRLF). 한 행이 하루다.
String buildDatasetCsv(List<LabeledDay> dataset) {
  final header = <String>[
    'dayKey',
    'featureSlot',
    'engine',
    'rule',
    'params',
    'stage',
    'baselineDays',
    'confidence',
    'index',
    'flowScore',
    for (final d in Domain.values) 'score_${d.name}',
    for (final p in palaceDefs) ...[
      'color_${p.id}',
      for (final s in kColorStats) 'z_${p.id}_$s',
    ],
    // 얼굴 전체의 색 (노출 보정). 기록만 하는 특징이라 판정·지수에는 들어 있지 않다.
    'norm',
    for (final s in _globalStats) 'face_$s',
    for (final s in _globalStats) 'z_face_$s',
    'rating',
    for (final d in Domain.values) 'event_${d.name}',
    'lagDays',
    'exposed',
    'sleep',
    'alcohol',
    'unwell',
  ];
  final lines = <String>[header.join(',')];
  for (final row in dataset) {
    final f = row.features;
    lines.add([
      row.dayKey,
      f?.slot.name ?? '',
      f?.engineVersion ?? '',
      f?.ruleVersion ?? '',
      f?.paramsVersion ?? '',
      f?.stage.name ?? '',
      f?.baselineDays.toString() ?? '',
      _num(f?.confidence),
      f?.index?.toString() ?? '',
      _num(f?.flowScore),
      for (final d in Domain.values) _num(f?.domainScores[d.name]),
      for (final p in palaceDefs) ...[
        f?.palace(p.id)?.color.name ?? '',
        for (final s in kColorStats) _num(f?.palace(p.id)?.stateZ[s]),
      ],
      f?.global?.normVersion ?? '',
      for (final s in _globalStats) _num(f?.global?.values[s]),
      for (final s in _globalStats) _num(f?.global?.stateZ[s]),
      row.rating?.toString() ?? '',
      for (final d in Domain.values) row.event(d)?.toString() ?? '',
      row.lagDays.toString(),
      row.exposed ? '1' : '0',
      row.context['sleep'] is String ? row.context['sleep'] as String : '',
      _flag(row.context['alcohol']),
      _flag(row.context['unwell']),
    ].join(','));
  }
  return '﻿${lines.join('\r\n')}\r\n';
}

const _globalStats = <String>['L', 'a', 'b'];

String _num(double? v) =>
    (v == null || !v.isFinite) ? '' : v.toStringAsFixed(3);

String _flag(Object? v) => v is bool ? (v ? '1' : '0') : '';
