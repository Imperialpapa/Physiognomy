import '../../core/reading.dart';
import '../reading/baseline.dart';
import '../reading/rules.dart';
import '../timeline/slot_clock.dart';
import 'answer.dart';

// 대화식 질문 (설계서 10.1절). 측정 직후, 풀이를 보여 주기 전에 묻는다.
//
// - 회고 질문은 지난 하루를 묻는다. 오늘 풀이를 보기 전이라 답이 풀이에 물들지 않는다.
//   물을 때 그날의 운세 내용을 다시 보여 주지 않는다.
// - 회고는 신호가 강했던 날만 골라 묻지 않는다. 측정한 날이면 똑같이 묻는다
//   (골라 물으면 라벨이 치우친다).
// - 한 번에 최대 3장: 하루 평가, 분야별 일, 오늘의 상황. 모두 건너뛸 수 있다.

/// 질문 문구나 보기가 바뀌면 올린다.
const int kQuestionSetVersion = 1;

/// 며칠 전까지의 하루를 물을지 (그보다 오래되면 기억이 흐려 묻지 않는다).
const int kMaxRecallDays = 3;

abstract final class QuestionIds {
  /// 하루 평가. value: {'rating': 1~5}
  static const retroRating = 'retro.rating';

  /// 분야별로 있었던 일. value: {'good': [분야 id…], 'bad': [분야 id…]}
  static const retroDomains = 'retro.domains';

  /// 오늘의 상황. value: {'sleep': good|normal|short, 'alcohol': bool, 'unwell': bool}
  static const ctxState = 'ctx.state';
}

/// 하루 평가 보기 (점수, 문구).
const ratingOptions = <(int, String)>[
  (5, '아주 좋았어요'),
  (4, '좋았어요'),
  (3, '보통이었어요'),
  (2, '별로였어요'),
  (1, '힘들었어요'),
];

/// 수면 보기 (값, 문구).
const sleepOptions = <(String, String)>[
  ('good', '푹 잤어요'),
  ('normal', '보통이에요'),
  ('short', '부족했어요'),
];

class PlannedQuestion {
  const PlannedQuestion({
    required this.id,
    required this.kind,
    required this.prompt,
    required this.targetDay,
    this.lagDays = 0,
    this.exposed = false,
  });

  final String id;
  final AnswerKind kind;
  final String prompt;
  final String targetDay;
  final int lagDays;
  final bool exposed;

  /// 이 질문에 대한 답을 만든다.
  Answer answer({
    required Reading reading,
    required DateTime askedAt,
    Map<String, Object?> value = const {},
    bool skipped = false,
  }) =>
      Answer(
        readingId: reading.id,
        questionId: id,
        questionVersion: kQuestionSetVersion,
        kind: kind,
        askedAt: askedAt,
        askedSlot: reading.slot,
        targetDay: targetDay,
        lagDays: lagDays,
        exposed: exposed,
        skipped: skipped,
        value: value,
      );
}

/// 며칠 전을 가리키는 말.
String dayWord(int lagDays) => switch (lagDays) {
      0 => '오늘',
      1 => '어제',
      2 => '그저께',
      _ => '$lagDays일 전',
    };

/// [reading] 직후에 물을 질문을 고른다 (없으면 빈 목록).
///
/// [interpretedDays]: 풀이를 보여 준 적이 있는 운세일.
List<PlannedQuestion> planQuestions({
  required Reading reading,
  required List<Reading> readings,
  required List<Answer> answers,
  Set<String> interpretedDays = const {},
}) {
  final today = reading.dayKey;
  bool asked(String questionId, String day) =>
      answers.any((a) => a.questionId == questionId && a.targetDay == day);

  // 회고할 날: 저녁이면 오늘, 아니면 가장 최근에 측정한 지난 날.
  String? target;
  if (reading.slot == Slot.evening) {
    target = today;
  } else {
    for (final r in readings) {
      if (r.dayKey.compareTo(today) >= 0) continue;
      if (target == null || r.dayKey.compareTo(target) > 0) target = r.dayKey;
    }
    if (target != null && daysBetween(target, today) > kMaxRecallDays) {
      target = null;
    }
  }

  final out = <PlannedQuestion>[];
  if (target != null) {
    final lag = daysBetween(target, today);
    final word = dayWord(lag);
    final exposed = interpretedDays.contains(target);
    if (!asked(QuestionIds.retroRating, target)) {
      out.add(PlannedQuestion(
        id: QuestionIds.retroRating,
        kind: AnswerKind.retro,
        prompt: '$word 하루는 어땠어요?',
        targetDay: target,
        lagDays: lag,
        exposed: exposed,
      ));
    }
    if (!asked(QuestionIds.retroDomains, target)) {
      out.add(PlannedQuestion(
        id: QuestionIds.retroDomains,
        kind: AnswerKind.retro,
        prompt: '$word 어떤 쪽에 일이 있었나요? 해당하는 것을 모두 골라 주세요.',
        targetDay: target,
        lagDays: lag,
        exposed: exposed,
      ));
    }
  }
  if (!asked(QuestionIds.ctxState, today)) {
    out.add(PlannedQuestion(
      id: QuestionIds.ctxState,
      kind: AnswerKind.context,
      prompt: '어젯밤 잠은 어땠어요?',
      targetDay: today,
    ));
  }
  return out;
}

/// [dayKey]의 상황 답변 (가장 최근 것). 풀이 문장을 다듬는 데 쓴다.
Map<String, Object?> contextFor(String dayKey, List<Answer> answers) {
  Answer? best;
  for (final a in answers) {
    if (a.questionId != QuestionIds.ctxState ||
        a.targetDay != dayKey ||
        a.skipped) {
      continue;
    }
    if (best == null || a.askedAt.isAfter(best.askedAt)) best = a;
  }
  return best?.value ?? const {};
}

/// 분야 id 목록을 정리한다 (모르는 값은 버린다).
List<String> cleanDomains(Object? raw) => [
      if (raw is List)
        for (final v in raw)
          if (v is String && Domain.fromName(v) != null) v,
    ];
