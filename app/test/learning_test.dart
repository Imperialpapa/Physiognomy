import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gisaek/core/reading.dart';
import 'package:gisaek/core/reading_store.dart';
import 'package:gisaek/core/stats.dart';
import 'package:gisaek/features/analysis/engine.dart';
import 'package:gisaek/features/dialogue/answer.dart';
import 'package:gisaek/features/dialogue/questions.dart';
import 'package:gisaek/features/learning/dataset.dart';
import 'package:gisaek/features/reading/interpretation.dart';
import 'package:gisaek/features/reading/interpreter.dart';
import 'package:gisaek/features/reading/rules.dart';
import 'package:gisaek/features/timeline/slot_clock.dart';

import 'support/sample_readings.dart';

Answer retro(
  String questionId,
  String targetDay,
  Reading askedWith,
  Map<String, Object?> value, {
  bool skipped = false,
  bool exposed = false,
  int lagDays = 1,
}) =>
    Answer(
      readingId: askedWith.id,
      questionId: questionId,
      questionVersion: kQuestionSetVersion,
      kind: AnswerKind.retro,
      askedAt: askedWith.takenAt,
      askedSlot: askedWith.slot,
      targetDay: targetDay,
      lagDays: lagDays,
      exposed: exposed,
      skipped: skipped,
      value: value,
    );

void main() {
  group('스피어만 상관', () {
    test('순서가 같으면 1, 반대면 −1', () {
      expect(spearman([1, 2, 3, 4], [10, 20, 25, 90]), closeTo(1, 1e-12));
      expect(spearman([1, 2, 3, 4], [9, 7, 5, 1]), closeTo(-1, 1e-12));
    });

    test('동점은 평균 순위', () {
      // x 순위 1, 2.5, 2.5, 4 / y 순위 1, 2, 3, 4
      expect(spearman([1, 2, 2, 3], [1, 2, 3, 4]), closeTo(0.948683, 1e-6));
    });

    test('쌍이 모자라거나 한쪽이 모두 같으면 NaN', () {
      expect(spearman([1, 2], [1, 2]).isNaN, isTrue);
      expect(spearman([1, 1, 1], [1, 2, 3]).isNaN, isTrue);
    });
  });

  group('학습 데이터', () {
    final history = morningHistory(8); // 11/10 ~ 11/17
    final morning = readingAt(DateTime(2026, 11, 18, 7, 30),
        metrics: faceMetrics(overrides: {'indang.dL': 3.0}));
    final evening = readingAt(DateTime(2026, 11, 18, 21, 0));
    final nextMorning = readingAt(DateTime(2026, 11, 19, 7, 30));
    final morningIt = interpret(
        reading: morning, history: history, now: morning.takenAt);
    final eveningIt = interpret(
        reading: evening,
        history: [...history, morning],
        now: evening.takenAt);

    test('그날 가장 이른 시간대의 풀이에 다음 날 받은 라벨을 잇는다', () {
      final answers = [
        retro(QuestionIds.retroRating, '2026-11-18', nextMorning,
            const {'rating': 4},
            exposed: true),
        retro(QuestionIds.retroDomains, '2026-11-18', nextMorning, const {
          'good': ['career'],
          'bad': ['health', 'career'],
        }),
        Answer(
          readingId: morning.id,
          questionId: QuestionIds.ctxState,
          questionVersion: kQuestionSetVersion,
          kind: AnswerKind.context,
          askedAt: morning.takenAt,
          askedSlot: Slot.morning,
          targetDay: '2026-11-18',
          value: const {'sleep': 'short', 'alcohol': false, 'unwell': false},
        ),
      ];
      final data = buildDataset(
          interpretations: [eveningIt, morningIt], answers: answers);
      expect(data, hasLength(1));
      final day = data.single;
      expect(day.dayKey, '2026-11-18');
      expect(day.features!.slot, Slot.morning);
      expect(day.features!.index, 63);
      expect(day.rating, 4);
      expect(day.lagDays, 1);
      expect(day.exposed, isTrue);
      expect(day.event(Domain.health), -1);
      expect(day.event(Domain.career), 0); // 좋은 일과 힘든 일이 함께
      expect(day.event(Domain.wealth), 0);
      expect(day.context['sleep'], 'short');
    });

    test('건너뛴 답은 라벨이 아니고, 상황 답변만 있는 날은 행이 없다', () {
      final answers = [
        retro(QuestionIds.retroRating, '2026-11-18', nextMorning, const {},
            skipped: true),
        retro(QuestionIds.retroDomains, '2026-11-17', morning,
            const {'good': <String>[], 'bad': <String>[]}),
      ];
      final data = buildDataset(
          interpretations: [morningIt], answers: answers);
      expect(data.map((d) => d.dayKey), ['2026-11-17']);
      expect(data.single.rating, isNull);
      expect(data.single.features, isNull); // 풀이를 남기기 전의 날
      expect(data.single.event(Domain.wealth), 0);
      expect(
          const LabeledDay(dayKey: 'x').event(Domain.wealth), isNull);
    });

    test('기준선이 없던 풀이는 특징으로 쓰지 않는다', () {
      final first = interpret(reading: morning, history: const []);
      expect(first.stage, ReadingStage.first);
      expect(featureOf([first]), isNull);
      expect(featureOf([first, eveningIt])!.slot, Slot.evening);
      expect(featureOf([eveningIt, morningIt])!.slot, Slot.morning);
    });

    test('CSV: 머리글과 행의 칸 수가 같다', () {
      final answers = [
        retro(QuestionIds.retroRating, '2026-11-18', nextMorning,
            const {'rating': 2}),
        retro(QuestionIds.retroRating, '2026-11-17', morning,
            const {'rating': 5}),
      ];
      final csv = buildDatasetCsv(buildDataset(
          interpretations: [morningIt], answers: answers));
      expect(csv.startsWith('﻿'), isTrue);
      final lines = csv.substring(1).trim().split('\r\n');
      expect(lines, hasLength(3));
      final header = lines.first.split(',');
      expect(header.take(3), ['dayKey', 'featureSlot', 'engine']);
      expect(header, contains('z_myeong_dL'));
      expect(header, contains('event_social'));
      for (final line in lines.skip(1)) {
        expect(line.split(','), hasLength(header.length));
      }
      final row = lines[2].split(',');
      expect(row[0], '2026-11-18');
      expect(row[header.indexOf('rule')], kRuleVersion);
      expect(row[header.indexOf('index')], '63');
      expect(row[header.indexOf('color_myeong')], 'hwangmyeong');
      expect(row[header.indexOf('rating')], '2');
      expect(row[header.indexOf('event_wealth')], ''); // 분야는 묻지 않았다
      // 풀이가 없는 날은 특징 칸이 비어 있다
      expect(lines[1].split(',')[header.indexOf('index')], '');
    });

    test('CSV: 얼굴 전체 색(노출 보정)은 기록만 하는 열로 따로 나간다', () {
      final withGlobal = [
        for (var d = 0; d < 8; d++)
          readingAt(DateTime(2026, 11, 10 + d, 7, 30),
              metrics: {...faceMetrics(), ...globalMetrics()}),
      ];
      final r = readingAt(DateTime(2026, 11, 18, 7, 30),
          metrics: {...faceMetrics(), ...globalMetrics(l: 52, gain: 1.2)});
      final it = interpret(reading: r, history: withGlobal, now: r.takenAt);
      final csv = buildDatasetCsv(buildDataset(interpretations: [
        it
      ], answers: [
        retro(QuestionIds.retroRating, '2026-11-18', nextMorning,
            const {'rating': 3}),
      ]));
      final lines = csv.substring(1).trim().split('\r\n');
      final header = lines.first.split(',');
      final row = lines[1].split(',');
      expect(row, hasLength(header.length));
      expect(row[header.indexOf('norm')], 'n1');
      expect(row[header.indexOf('rule')], 'r0.2');
      expect(double.parse(row[header.indexOf('face_L')]), closeTo(52, 1e-3));
      expect(double.parse(row[header.indexOf('z_face_L')]), lessThan(-2));
      // 얼굴 전체가 어두워졌어도 기색 지수는 그대로다 (판정에 쓰지 않는다)
      expect(row[header.indexOf('index')], '50');

      // 배경 기준이 없던 풀이는 빈칸
      final plain = buildDatasetCsv(buildDataset(interpretations: [
        morningIt
      ], answers: [
        retro(QuestionIds.retroRating, '2026-11-18', nextMorning,
            const {'rating': 3}),
      ])).substring(1).trim().split('\r\n')[1].split(',');
      expect(plain[header.indexOf('norm')], '');
      expect(plain[header.indexOf('z_face_L')], '');
    });

    test('상관은 짝지어진 날이 8일 이상일 때만 낸다', () {
      List<LabeledDay> days(int n) => [
            for (var i = 0; i < n; i++)
              LabeledDay(
                dayKey: 'd$i',
                rating: 1 + i % 5,
                features: Interpretation.fromJson({
                  ...morningIt.toJson(),
                  'index': 40 + (i % 5) * 5,
                }),
              ),
          ];
      final few = learningStats(days(7));
      expect(few.pairedDays, 7);
      expect(few.indexVsRating.isNaN, isTrue);
      final enough = learningStats(days(10));
      expect(enough.labeledDays, 10);
      expect(enough.indexVsRating, closeTo(1, 1e-12));
      // 평가만 있고 풀이가 없는 날은 짝에서 빠진다
      final mixed = learningStats(
          [...days(8), const LabeledDay(dayKey: 'x', rating: 3)]);
      expect(mixed.labeledDays, 9);
      expect(mixed.pairedDays, 8);
    });
  });

  group('저장소: 풀이·답변·규칙 숫자', () {
    test('추가·불러오기·삭제', () async {
      final dir = await Directory.systemTemp.createTemp('gisaek_learning');
      addTearDown(() => dir.delete(recursive: true));
      final store = ReadingStore(dir);
      expect(await store.loadInterpretations(), isEmpty);
      expect(await store.loadAnswers(), isEmpty);
      expect((await store.loadRuleParams()).version, 'p0.1');

      final result = BurstResult(
        metrics: faceMetrics(),
        spread: const {},
        quality: 0.9,
        frameQualities: const [0.9],
        zoneRects: const {},
        zoneCounts: const {},
        cropJpg: utf8.encode('jpg'),
        overlayJpg: utf8.encode('jpg2'),
        framesUsed: 1,
        warnings: const [],
      );
      Future<Reading> add(DateTime t) => store.add(
          result: result,
          takenAt: t,
          clock: clock,
          context: const {},
          platform: 'test');
      final a = await add(DateTime(2026, 11, 17, 7, 30));
      final b = await add(DateTime(2026, 11, 18, 7, 30));

      final itA = interpret(reading: a, history: [a], now: a.takenAt);
      final itB = interpret(reading: b, history: [a, b], now: b.takenAt);
      await store.addInterpretation(itB);
      await store.addInterpretation(itA);
      final answer = retro(
          QuestionIds.retroRating, a.dayKey, b, const {'rating': 5});
      await store.addAnswer(answer);
      // 깨진 줄이 섞여도 나머지는 읽는다
      await File('${dir.path}/answers.jsonl')
          .writeAsString('{broken\n', mode: FileMode.append);

      final loaded = await store.loadInterpretations();
      expect(loaded.map((i) => i.readingId), [a.id, b.id]); // 만든 순
      expect(loaded.last.stage, ReadingStage.early);
      final answers = await store.loadAnswers();
      expect(answers.single.id, answer.id);
      expect(answers.single.value['rating'], 5);

      // 측정을 지우면 그 풀이도 지워지고, 답변은 남는다
      await store.delete({a.id});
      expect((await store.loadInterpretations()).map((i) => i.readingId),
          [b.id]);
      expect(await store.loadAnswers(), hasLength(1));

      await store.deleteAll();
      expect(await store.loadAll(), isEmpty);
      expect(await store.loadInterpretations(), isEmpty);
      expect(await store.loadAnswers(), isEmpty);
    });

    test('rule_params.json이 있으면 그 숫자를 쓰고, 깨졌으면 기본값', () async {
      final dir = await Directory.systemTemp.createTemp('gisaek_params');
      addTearDown(() => dir.delete(recursive: true));
      final store = ReadingStore(dir);
      final file = File('${dir.path}/rule_params.json');
      await file.writeAsString(jsonEncode({'version': 'p0.2', 'dark': 1.5}));
      final p = await store.loadRuleParams();
      expect(p.version, 'p0.2');
      expect(p.dark, 1.5);
      expect(p.bright, RuleParams.defaults.bright);
      await file.writeAsString('{not json');
      expect((await store.loadRuleParams()).version, 'p0.1');
    });
  });
}
