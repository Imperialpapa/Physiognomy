import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gisaek/core/reading.dart';
import 'package:gisaek/core/reading_store.dart';
import 'package:gisaek/features/dialogue/questions.dart';
import 'package:gisaek/features/history/history_screen.dart';
import 'package:gisaek/features/home/home_screen.dart';
import 'package:gisaek/features/physiognomy/innate_screen.dart';
import 'package:gisaek/features/reading/interpretation.dart';
import 'package:gisaek/features/reading/interpreter.dart';
import 'package:gisaek/features/reading/reading_screen.dart';

import 'support/sample_readings.dart';

// 화면 흐름 테스트. 저장소는 임시 폴더의 실제 파일을 쓴다.

Future<ReadingStore> storeWith(List<Reading> readings) async {
  final dir = await Directory.systemTemp.createTemp('gisaek_screens');
  addTearDown(() => dir.delete(recursive: true));
  await File('${dir.path}/readings.jsonl').writeAsString(
      readings.map((r) => '${jsonEncode(r.toJson())}\n').join());
  return ReadingStore(dir);
}

/// 파일 입출력이 끝나고 화면이 다시 그려질 때까지 기다린다.
/// (테스트의 가짜 시계 안에서는 실제 입출력이 한 단계씩만 진행된다)
Future<void> settle(WidgetTester tester, [int rounds = 25]) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 8)));
    await tester.pump();
  }
}

Future<void> tapText(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settle(tester);
}

/// 폰 화면(360×740)에 글자를 1.3배로 키운 조건. 좁은 화면에서 글자가 넘치면
/// 그리는 중에 오류가 나서 테스트가 실패한다.
void usePhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2220);
  tester.view.devicePixelRatio = 3.0;
  tester.platformDispatcher.textScaleFactorTestValue = 1.3;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// 화면을 끝까지 내려 보며 모든 부분을 한 번씩 그린다.
Future<void> scrollThrough(WidgetTester tester) async {
  final scrollable = find.byType(Scrollable).first;
  for (var i = 0; i < 14; i++) {
    await tester.drag(scrollable, const Offset(0, -350));
    await tester.pump();
  }
}

void main() {
  final today = readingAt(DateTime(2026, 11, 18, 7, 30),
      metrics: faceMetrics(overrides: {'indang.dL': 3.0}));

  testWidgets('질문에 답하면 풀이가 나오고, 답과 풀이가 저장된다', (tester) async {
    late ReadingStore store;
    await tester.runAsync(() async {
      store = await storeWith([...morningHistory(8), today]);
    });
    await tester.pumpWidget(MaterialApp(
      home: ReadingScreen(
          store: store, reading: today, clock: clock, fresh: true),
    ));
    await settle(tester);

    // 1. 지난 하루: 풀이를 보여 주기 전에 묻는다
    expect(find.text('어제 하루는 어땠어요?'), findsOneWidget);
    expect(find.text('기색 지수'), findsNothing);
    await tapText(tester, find.text('좋았어요'));

    // 2. 분야별로 있었던 일
    expect(find.textContaining('어제 어떤 쪽에 일이 있었나요?'), findsOneWidget);
    expect(find.text('특별한 일 없었어요'), findsOneWidget);
    await tapText(tester, find.widgetWithText(FilterChip, '재물').first);
    await tapText(tester, find.widgetWithText(FilterChip, '건강').last);
    await tapText(tester, find.text('다음'));

    // 3. 오늘의 상황
    expect(find.text('어젯밤 잠은 어땠어요?'), findsOneWidget);
    expect(find.text('좋았던 쪽: 재물 · 힘들었던 쪽: 건강'), findsOneWidget);
    await tapText(tester, find.text('부족했어요'));
    await tapText(tester, find.text('풀이 보기'));

    // 풀이
    expect(find.text('인당이 밝아요 · 전체 운과 의지에 좋은 흐름'), findsOneWidget);
    expect(find.text('63'), findsOneWidget);
    expect(find.text('어제 아침보다 주요 부위의 기색이 밝아졌어요.'), findsOneWidget);
    expect(find.text('인당 · 명궁 · 황명'), findsOneWidget);
    expect(find.text('완료'), findsOneWidget);
    expect(find.text('한 번 더 측정'), findsOneWidget);

    await tester.runAsync(() async {
      final answers = await store.loadAnswers();
      expect(answers.map((a) => a.questionId), [
        QuestionIds.retroRating,
        QuestionIds.retroDomains,
        QuestionIds.ctxState,
      ]);
      expect(answers[0].value['rating'], 4);
      expect(answers[0].targetDay, '2026-11-17');
      expect(answers[0].beforeResult, isTrue);
      expect(answers[0].exposed, isFalse);
      expect(answers[1].value['good'], ['wealth']);
      expect(answers[1].value['bad'], ['health']);
      expect(answers[2].value['sleep'], 'short');
      expect(answers[2].targetDay, '2026-11-18');

      final interpretations = await store.loadInterpretations();
      expect(interpretations.single.readingId, today.id);
      expect(interpretations.single.index, 63);
    });
  });

  testWidgets('건너뛰어도 풀이가 나오고, 같은 날 다시 재면 묻지 않는다', (tester) async {
    late ReadingStore store;
    final again = readingAt(DateTime(2026, 11, 18, 7, 32));
    await tester.runAsync(() async {
      store = await storeWith([...morningHistory(8), today, again]);
    });
    await tester.pumpWidget(MaterialApp(
      home: ReadingScreen(
          store: store, reading: today, clock: clock, fresh: true),
    ));
    await settle(tester);
    for (var i = 0; i < 3; i++) {
      await tapText(tester, find.text('건너뛰기'));
    }
    expect(find.text('기색 지수'), findsOneWidget);

    // 두 번째 측정: 질문 없이 바로 풀이
    await tester.pumpWidget(MaterialApp(
      home: ReadingScreen(
          key: const ValueKey('again'),
          store: store,
          reading: again,
          clock: clock,
          fresh: true),
    ));
    await settle(tester);
    expect(find.text('건너뛰기'), findsNothing);
    expect(find.text('기색 지수'), findsOneWidget);

    await tester.runAsync(() async {
      final answers = await store.loadAnswers();
      expect(answers, hasLength(3));
      expect(answers.every((a) => a.skipped), isTrue);
      final interpretations = await store.loadInterpretations();
      expect(interpretations, hasLength(2));
      expect(interpretations.last.readingIds, hasLength(2));
    });
  });

  testWidgets('첫 측정은 판정 없이 안내와 나의 관상 버튼을 보여 준다', (tester) async {
    late ReadingStore store;
    await tester.runAsync(() async {
      store = await storeWith([today]);
    });
    await tester.pumpWidget(MaterialApp(
      home: ReadingScreen(
          store: store, reading: today, clock: clock, fresh: true),
    ));
    await settle(tester);
    expect(find.text('어젯밤 잠은 어땠어요?'), findsOneWidget);
    await tapText(tester, find.text('풀이 보기'));
    expect(find.text('첫 기록을 남겼어요'), findsOneWidget);
    expect(find.text('기색 지수'), findsNothing);
    expect(find.text('나의 관상 보기'), findsOneWidget);

    await tester.runAsync(() async {
      final it = (await store.loadInterpretations()).single;
      expect(it.stage, ReadingStage.first);
    });
  });

  testWidgets('나의 관상: 얼굴형과 부위별 풀이', (tester) async {
    late ReadingStore store;
    await tester.runAsync(() async {
      store = await storeWith([
        readingAt(DateTime(2026, 11, 18, 7, 30), metrics: const {
          'shape.faceW_cheek': 2.52,
          'shape.faceW_mouth': 2.3184,
          'shape.faceLen': 1.8,
          'shape.noseLen': 0.62,
          'shape.noseW': 0.52,
          'shape.mouthW': 0.80,
          'shape.browGap': 0.55,
          'shape.browH': 0.40,
          'shape.earL': 0.30,
          'shape.earR': 0.30,
        }),
      ]);
    });
    await tester.pumpWidget(MaterialApp(home: InnateScreen(store: store)));
    await settle(tester);
    expect(find.text('얼굴형 · 오행'), findsOneWidget);
    expect(find.text('토형(土)'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('명궁 (미간)'), 200);
    expect(find.text('넓은 편'), findsWidgets);
  });

  testWidgets('나의 관상: 측정이 없으면 안내만 보여 준다', (tester) async {
    late ReadingStore store;
    await tester.runAsync(() async {
      store = await storeWith(const []);
    });
    await tester.pumpWidget(MaterialApp(home: InnateScreen(store: store)));
    await settle(tester);
    expect(find.textContaining('아직 풀이할 측정이 없어요'), findsOneWidget);
  });

  testWidgets('기록 화면: 학습 데이터 탭에 쌓인 양을 보여 준다', (tester) async {
    late ReadingStore store;
    await tester.runAsync(() async {
      store = await storeWith([...morningHistory(8), today]);
    });
    // 풀이와 답을 먼저 남긴다
    await tester.pumpWidget(MaterialApp(
      home: ReadingScreen(
          store: store, reading: today, clock: clock, fresh: true),
    ));
    await settle(tester);
    await tapText(tester, find.text('좋았어요'));
    await tapText(tester, find.text('특별한 일 없었어요'));
    await tapText(tester, find.text('풀이 보기'));

    await tester.pumpWidget(MaterialApp(
      home: HistoryScreen(store: store, clock: clock),
    ));
    await settle(tester);
    expect(find.text('기록 · 데이터'), findsOneWidget);
    await tester.tap(find.text('학습 데이터'));
    await tester.pumpAndSettle();
    expect(find.text('쌓인 데이터'), findsOneWidget);
    expect(find.text('풀이 1건 · 답변 3건 (건너뜀 0건)'), findsOneWidget);
    // 어제의 평가는 붙었지만 어제는 풀이를 남기기 전이라 짝은 아직 없다
    expect(find.text('하루 평가가 붙은 날 1일 · 그중 기색 지수와 짝지어진 날 0일'),
        findsOneWidget);
    expect(find.text('학습 데이터 CSV 내보내기'), findsOneWidget);
  });

  group('폰 화면 크기 + 큰 글자에서도 넘치지 않는다', () {
    // 좋은 기색과 주의할 기색이 함께 있어 조언·행운 색까지 모두 그려지는 측정
    final mixed = readingAt(DateTime(2026, 11, 18, 7, 30),
        metrics: faceMetrics(overrides: {
          'indang.dL': 3.0,
          'undereyeL.dL': -3.0,
          'undereyeR.dL': -3.0,
          'undereyeL.db': -2.0,
          'undereyeR.db': -2.0,
          'nose.da': 2.5,
          'nose.dL': -2.0,
        }));

    testWidgets('질문 → 풀이', (tester) async {
      usePhone(tester);
      late ReadingStore store;
      await tester.runAsync(() async {
        store = await storeWith([...morningHistory(8), mixed]);
      });
      await tester.pumpWidget(MaterialApp(
        home: ReadingScreen(
            store: store, reading: mixed, clock: clock, fresh: true),
      ));
      await settle(tester);
      await tapText(tester, find.text('아주 좋았어요'));
      // 분야를 모두 고른 가장 긴 답
      for (final label in ['재물', '직장', '연애', '건강', '대인']) {
        await tapText(tester, find.widgetWithText(FilterChip, label).first);
      }
      await tapText(tester, find.text('다음'));
      await tapText(tester, find.text('부족했어요'));
      await tapText(tester, find.widgetWithText(FilterChip, '어제 술을 마셨어요'));
      await tapText(tester, find.text('풀이 보기'));
      expect(find.text('기색 지수'), findsOneWidget);
      await scrollThrough(tester);
      expect(find.textContaining('오락'), findsWidgets);
    });

    testWidgets('기준선을 만드는 중의 풀이', (tester) async {
      usePhone(tester);
      final early = readingAt(DateTime(2026, 11, 12, 7, 30),
          metrics: mixed.metrics);
      late ReadingStore store;
      await tester.runAsync(() async {
        store = await storeWith([...morningHistory(2), early]);
      });
      await tester.pumpWidget(MaterialApp(
        home: ReadingScreen(
            store: store, reading: early, clock: clock, fresh: true),
      ));
      await settle(tester);
      for (var i = 0; i < 3; i++) {
        await tapText(tester, find.text('건너뛰기'));
      }
      expect(find.textContaining('기준선'), findsWidgets);
      await scrollThrough(tester);
    });

    testWidgets('나의 관상', (tester) async {
      usePhone(tester);
      late ReadingStore store;
      await tester.runAsync(() async {
        store = await storeWith([
          readingAt(DateTime(2026, 11, 18, 7, 30), metrics: const {
            'shape.faceW_cheek': 2.52,
            'shape.faceW_mouth': 2.268,
            'shape.faceLen': 1.8,
            'shape.noseLen': 0.70,
            'shape.noseW': 0.60,
            'shape.mouthW': 0.70,
            'shape.browGap': 0.55,
            'shape.browH': 0.30,
            'shape.earL': 0.36,
            'shape.earR': 0.36,
          }),
        ]);
      });
      await tester.pumpWidget(MaterialApp(home: InnateScreen(store: store)));
      await settle(tester);
      expect(find.text('얼굴형 · 오행'), findsOneWidget);
      await scrollThrough(tester);
      await tapText(tester, find.text('측정값 보기'));
      await scrollThrough(tester);
    });

    testWidgets('기록 · 데이터의 세 탭', (tester) async {
      usePhone(tester);
      late ReadingStore store;
      await tester.runAsync(() async {
        store = await storeWith([...morningHistory(8), mixed]);
      });
      await tester.pumpWidget(MaterialApp(
        home: ReadingScreen(
            store: store, reading: mixed, clock: clock, fresh: true),
      ));
      await settle(tester);
      for (var i = 0; i < 3; i++) {
        await tapText(tester, find.text('건너뛰기'));
      }
      await tester.pumpWidget(MaterialApp(
        home: HistoryScreen(store: store, clock: clock),
      ));
      await settle(tester);
      for (final tab in ['반복성', '학습 데이터', '기록']) {
        await tester.tap(find.widgetWithText(Tab, tab));
        await tester.pumpAndSettle();
      }
      // 얼굴 양옆 배경이 없는 옛 기록뿐이면 보정값이 없다고 알려 준다
      await tester.tap(find.widgetWithText(Tab, '반복성'));
      await tester.pumpAndSettle();
      expect(find.text('얼굴 전체 색 · 노출 보정'), findsOneWidget);
      expect(find.textContaining('이 버전으로 측정한 기록부터 보정값이 생겨요'),
          findsOneWidget);
      await tester.tap(find.widgetWithText(Tab, '학습 데이터'));
      await tester.pumpAndSettle();
      expect(find.text('쌓인 데이터'), findsOneWidget);
    });

    testWidgets('반복성 탭: 노출 보정 전후 비교', (tester) async {
      usePhone(tester);
      // 3일 동안 아침마다 3회 연속 측정. 얼굴은 날마다 조금 다르고, 노출은 제멋대로다.
      const dayL = [55.0, 56.5, 53.5];
      const gains = [0.92, 1.0, 1.1, 1.08, 0.9, 1.0, 0.95, 1.12, 1.02];
      late ReadingStore store;
      await tester.runAsync(() async {
        store = await storeWith([
          for (var d = 0; d < 3; d++)
            for (var i = 0; i < 3; i++)
              readingAt(DateTime(2026, 11, 10 + d, 7, 30 + i), metrics: {
                ...faceMetrics(),
                ...globalMetrics(l: dayL[d], gain: gains[d * 3 + i]),
              }),
        ]);
      });
      await tester.pumpWidget(MaterialApp(
        home: HistoryScreen(store: store, clock: clock),
      ));
      await settle(tester);
      await tester.tap(find.widgetWithText(Tab, '반복성'));
      await tester.pumpAndSettle();
      expect(find.text('얼굴 전체 색 · 노출 보정'), findsOneWidget);
      expect(find.text('보정값이 있는 측정 9회'), findsOneWidget);
      expect(find.text('밝기 L*'), findsOneWidget);
      // 보정 후에는 측정 잡음이 사라지고 날마다의 차이(1.50)만 남는다
      expect(find.textContaining('→ 0.00 · 일간 1.50'), findsOneWidget);
      expect(find.text('0.00 통과'), findsWidgets);
      await scrollThrough(tester);
    });

    testWidgets('홈: 오늘의 기색 카드', (tester) async {
      usePhone(tester);
      // 홈은 실제 시계로 "오늘"을 정하므로 지금 시각 기준의 기록을 만든다.
      final now = DateTime.now();
      final history = [
        for (var d = 8; d >= 1; d--)
          readingAt(now.subtract(Duration(days: d)),
              metrics: faceMetrics(jitter: d.isEven ? 0.05 : -0.05)),
      ];
      final today = readingAt(now, metrics: mixed.metrics);
      late ReadingStore store;
      await tester.runAsync(() async {
        store = await storeWith([...history, today]);
        await store.addInterpretation(interpret(
            reading: today, history: [...history, today], now: now));
      });
      await tester.pumpWidget(MaterialApp(home: HomeScreen(store: store)));
      await settle(tester);
      expect(find.text('오늘 ${today.slot.label} 기색'), findsOneWidget);
      expect(find.text('측정 시작'), findsOneWidget);
      final button = tester.widget<FilledButton>(find.ancestor(
        of: find.text('측정 시작'),
        matching: find.byWidgetPredicate((w) => w is FilledButton),
      ));
      expect(button.onPressed, isNotNull);
      await scrollThrough(tester);
    });
  });
}
