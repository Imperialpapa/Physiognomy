import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gisaek/core/reading.dart';
import 'package:gisaek/features/dialogue/answer.dart';
import 'package:gisaek/features/dialogue/questions.dart';
import 'package:gisaek/features/timeline/slot_clock.dart';

import 'support/sample_readings.dart';

/// [plan]의 질문에 모두 답한 것으로 친다.
List<Answer> answerAll(List<PlannedQuestion> plan, Reading reading) => [
      for (final q in plan)
        q.answer(reading: reading, askedAt: reading.takenAt, value: const {}),
    ];

void main() {
  group('질문 고르기', () {
    final yesterday = readingAt(DateTime(2026, 11, 17, 7, 30));
    final today = readingAt(DateTime(2026, 11, 18, 7, 30));

    test('아침에는 어제 하루를 먼저 묻고, 오늘의 상황을 묻는다', () {
      final plan = planQuestions(
          reading: today, readings: [yesterday, today], answers: const []);
      expect(plan.map((q) => q.id), [
        QuestionIds.retroRating,
        QuestionIds.retroDomains,
        QuestionIds.ctxState,
      ]);
      expect(plan[0].prompt, '어제 하루는 어땠어요?');
      expect(plan[0].kind, AnswerKind.retro);
      expect(plan[0].targetDay, '2026-11-17');
      expect(plan[0].lagDays, 1);
      expect(plan[0].exposed, isFalse);
      expect(plan[2].kind, AnswerKind.context);
      expect(plan[2].targetDay, '2026-11-18');
    });

    test('한 번 물은 것은 같은 날 다시 묻지 않는다 (건너뛴 것 포함)', () {
      final plan = planQuestions(
          reading: today, readings: [yesterday, today], answers: const []);
      final answers = [
        plan[0].answer(
            reading: today, askedAt: today.takenAt, value: const {'rating': 4}),
        plan[1].answer(reading: today, askedAt: today.takenAt, skipped: true),
        plan[2].answer(reading: today, askedAt: today.takenAt),
      ];
      final again = readingAt(DateTime(2026, 11, 18, 7, 31));
      expect(
        planQuestions(
            reading: again,
            readings: [yesterday, today, again],
            answers: answers),
        isEmpty,
      );
      // 일부만 답했으면 남은 것만 묻는다
      expect(
        planQuestions(
            reading: again,
            readings: [yesterday, today, again],
            answers: answers.take(1).toList()).map((q) => q.id),
        [QuestionIds.retroDomains, QuestionIds.ctxState],
      );
    });

    test('며칠 쉬었으면 가장 최근에 잰 날을 묻고, 사흘이 넘으면 묻지 않는다', () {
      final twoAgo = readingAt(DateTime(2026, 11, 16, 7, 30));
      final plan = planQuestions(
          reading: today, readings: [twoAgo, today], answers: const []);
      expect(plan.first.prompt, '그저께 하루는 어땠어요?');
      expect(plan.first.lagDays, 2);

      final threeAgo = readingAt(DateTime(2026, 11, 15, 7, 30));
      expect(
        planQuestions(
                reading: today, readings: [threeAgo, today], answers: const [])
            .first
            .prompt,
        '3일 전 하루는 어땠어요?',
      );

      final fourAgo = readingAt(DateTime(2026, 11, 14, 7, 30));
      expect(
        planQuestions(
                reading: today, readings: [fourAgo, today], answers: const [])
            .map((q) => q.id),
        [QuestionIds.ctxState],
      );
    });

    test('첫 측정에는 오늘의 상황만 묻는다', () {
      expect(
        planQuestions(reading: today, readings: [today], answers: const [])
            .map((q) => q.id),
        [QuestionIds.ctxState],
      );
    });

    test('저녁에는 오늘 하루를 묻고, 다음 날 아침에는 다시 묻지 않는다', () {
      final evening = readingAt(DateTime(2026, 11, 18, 21, 0));
      expect(evening.slot, Slot.evening);
      final plan = planQuestions(
        reading: evening,
        readings: [yesterday, today, evening],
        answers: answerAll(
            planQuestions(
                reading: today,
                readings: [yesterday, today],
                answers: const []),
            today),
      );
      expect(plan.map((q) => q.id),
          [QuestionIds.retroRating, QuestionIds.retroDomains]);
      expect(plan.first.prompt, '오늘 하루는 어땠어요?');
      expect(plan.first.targetDay, '2026-11-18');
      expect(plan.first.lagDays, 0);

      final nextMorning = readingAt(DateTime(2026, 11, 19, 7, 30));
      final next = planQuestions(
        reading: nextMorning,
        readings: [yesterday, today, evening, nextMorning],
        answers: answerAll(plan, evening),
      );
      expect(next.map((q) => q.id), [QuestionIds.ctxState]);
    });

    test('새벽 측정은 전날 저녁으로 치고 그날 하루를 묻는다', () {
      final late = readingAt(DateTime(2026, 11, 19, 1, 0));
      expect(late.dayKey, '2026-11-18');
      final plan = planQuestions(
          reading: late, readings: [today, late], answers: const []);
      expect(plan.first.targetDay, '2026-11-18');
      expect(plan.first.prompt, '오늘 하루는 어땠어요?');
    });

    test('그날의 풀이를 본 적이 있는지 기록한다', () {
      final plan = planQuestions(
        reading: today,
        readings: [yesterday, today],
        answers: const [],
        interpretedDays: const {'2026-11-17'},
      );
      expect(plan[0].exposed, isTrue);
      expect(plan[1].exposed, isTrue);
      expect(plan[2].exposed, isFalse);
    });
  });

  group('답변', () {
    final reading = readingAt(DateTime(2026, 11, 18, 7, 30));
    const question = PlannedQuestion(
      id: QuestionIds.retroDomains,
      kind: AnswerKind.retro,
      prompt: '어제 어떤 쪽에 일이 있었나요?',
      targetDay: '2026-11-17',
      lagDays: 1,
      exposed: true,
    );

    test('저장 형식 왕복', () {
      final a = question.answer(
        reading: reading,
        askedAt: DateTime(2026, 11, 18, 7, 31, 5, 120),
        value: const {
          'good': ['wealth'],
          'bad': <String>[],
        },
      );
      final back = Answer.fromJson(
          jsonDecode(jsonEncode(a.toJson())) as Map<String, dynamic>);
      expect(back.id, '${reading.id}:retro.domains');
      expect(back.questionVersion, kQuestionSetVersion);
      expect(back.kind, AnswerKind.retro);
      expect(back.askedAt, a.askedAt);
      expect(back.askedSlot, Slot.morning);
      expect(back.targetDay, '2026-11-17');
      expect(back.lagDays, 1);
      expect(back.exposed, isTrue);
      expect(back.beforeResult, isTrue);
      expect(back.skipped, isFalse);
      expect(cleanDomains(back.value['good']), ['wealth']);
      expect(cleanDomains(back.value['bad']), isEmpty);
    });

    test('오늘의 상황은 건너뛰지 않은 가장 최근 답을 쓴다', () {
      const ctx = PlannedQuestion(
        id: QuestionIds.ctxState,
        kind: AnswerKind.context,
        prompt: '어젯밤 잠은 어땠어요?',
        targetDay: '2026-11-18',
      );
      final answers = [
        ctx.answer(
            reading: reading,
            askedAt: DateTime(2026, 11, 18, 7, 31),
            value: const {'sleep': 'short', 'alcohol': true}),
        ctx.answer(
            reading: reading,
            askedAt: DateTime(2026, 11, 18, 12, 0),
            skipped: true),
      ];
      expect(contextFor('2026-11-18', answers)['sleep'], 'short');
      expect(contextFor('2026-11-17', answers), isEmpty);
    });

    test('모르는 분야 값은 버린다', () {
      expect(cleanDomains(['wealth', 'luck', 3, 'social']),
          ['wealth', 'social']);
      expect(cleanDomains(null), isEmpty);
    });
  });
}
