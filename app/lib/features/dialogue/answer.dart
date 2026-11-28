import '../timeline/slot_clock.dart';

// 대화에서 받은 답변 1건. 학습 데이터의 "라벨"과 "상황" 쪽이다 (설계서 10.4절).
//
// 값만이 아니라 언제, 어느 날에 대해, 풀이를 보기 전에 물었는지까지 남긴다.
// 라벨은 측정값과 달리 나중에 다시 만들 수 없어서, 수집 조건을 처음부터 기록해 둔다.

enum AnswerKind {
  /// 회고: 지난 하루가 어땠는지. 그날 풀이의 결과 라벨이 된다.
  retro,

  /// 상황: 수면·음주·컨디션. 오늘 풀이의 맥락이 된다.
  context;

  static AnswerKind fromName(String? name) => AnswerKind.values
      .firstWhere((k) => k.name == name, orElse: () => AnswerKind.context);
}

class Answer {
  const Answer({
    required this.readingId,
    required this.questionId,
    required this.questionVersion,
    required this.kind,
    required this.askedAt,
    required this.askedSlot,
    required this.targetDay,
    this.lagDays = 0,
    this.exposed = false,
    this.beforeResult = true,
    this.skipped = false,
    this.value = const {},
  });

  /// 이 질문을 띄운 측정.
  final String readingId;

  /// 질문 id (questions.dart)와 질문 세트 버전.
  final String questionId;
  final int questionVersion;
  final AnswerKind kind;
  final DateTime askedAt;
  final Slot askedSlot;

  /// 답이 가리키는 운세일. 회고는 평가받는 날, 상황은 물은 날.
  final String targetDay;

  /// 물은 날 − 가리키는 날 (기억에 의존한 정도).
  final int lagDays;

  /// 가리키는 날의 풀이를 사용자가 이미 본 적이 있는지 (기대 효과 분석용).
  final bool exposed;

  /// 오늘 풀이를 보여 주기 전에 받은 답인지.
  final bool beforeResult;
  final bool skipped;

  /// 답. 질문마다 모양이 다르다 (questions.dart).
  final Map<String, Object?> value;

  String get id => '$readingId:$questionId';

  Map<String, Object?> toJson() => {
        'readingId': readingId,
        'questionId': questionId,
        'questionVersion': questionVersion,
        'kind': kind.name,
        'askedAt': askedAt.millisecondsSinceEpoch,
        'askedSlot': askedSlot.name,
        'targetDay': targetDay,
        'lagDays': lagDays,
        'exposed': exposed,
        'beforeResult': beforeResult,
        'skipped': skipped,
        'value': value,
      };

  factory Answer.fromJson(Map<String, dynamic> j) => Answer(
        readingId: j['readingId'] as String,
        questionId: j['questionId'] as String,
        questionVersion: (j['questionVersion'] as num?)?.toInt() ?? 0,
        kind: AnswerKind.fromName(j['kind'] as String?),
        askedAt:
            DateTime.fromMillisecondsSinceEpoch((j['askedAt'] as num).toInt()),
        askedSlot: Slot.fromName(j['askedSlot'] as String? ?? ''),
        targetDay: j['targetDay'] as String,
        lagDays: (j['lagDays'] as num?)?.toInt() ?? 0,
        exposed: j['exposed'] == true,
        beforeResult: j['beforeResult'] != false,
        skipped: j['skipped'] == true,
        value: Map<String, Object?>.from((j['value'] as Map?) ?? const {}),
      );
}
