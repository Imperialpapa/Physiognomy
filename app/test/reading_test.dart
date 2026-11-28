import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gisaek/core/reading.dart';
import 'package:gisaek/features/analysis/exposure.dart';
import 'package:gisaek/features/reading/baseline.dart';
import 'package:gisaek/features/reading/interpretation.dart';
import 'package:gisaek/features/reading/interpreter.dart';
import 'package:gisaek/features/reading/rules.dart';
import 'package:gisaek/features/reading/templates.dart';
import 'package:gisaek/features/timeline/slot_clock.dart';

import 'support/sample_readings.dart';

void main() {
  group('오색 판정', () {
    GiColor j(double l, double a, double b, [double u = 0]) =>
        judgeColor(zL: l, za: a, zb: b, zUnif: u);

    test('설계서 2.2절 표대로 가른다', () {
      expect(j(0.8, 0, 0), GiColor.hwangmyeong);
      expect(j(0.8, 0, 0, 1.0), GiColor.pyeong); // 밝아졌지만 얼룩졌다
      expect(j(0, 1.0, 0), GiColor.hong);
      expect(j(-0.4, 1.0, 0), GiColor.hong); // 밝기 유지
      expect(j(-0.8, 1.0, 0), GiColor.jeok);
      expect(j(-0.8, 0, -0.8), GiColor.cheong);
      expect(j(1.0, -1.0, 0), GiColor.baek);
      expect(j(-1.2, 0, 0), GiColor.am);
      expect(j(-0.8, 0, 0), GiColor.pyeong); // 조금 어두워진 것만으로는 판정하지 않는다
      expect(j(0.3, 0.3, -0.3), GiColor.pyeong);
    });

    test('밝기 z가 없으면 판정하지 않는다', () {
      expect(j(double.nan, 2, 2), GiColor.pyeong);
    });

    test('분야 점수를 별 개수로', () {
      expect([-2.0, -1.0, 0.0, 1.0, 2.0].map(levelOf), [1, 2, 3, 4, 5]);
      expect(levelOf(-0.5), 2);
      expect(levelOf(0.49), 3);
    });
  });

  group('문장 틀', () {
    test('받침에 맞는 조사', () {
      expect(withJosa('인당', '이'), '인당이');
      expect(withJosa('광대', '이'), '광대가');
      expect(withJosa('재물', '은'), '재물은');
      expect(withJosa('연애', '은'), '연애는');
      expect(withJosa('턱', '을'), '턱을');
      expect(withJosa('산근', '으로'), '산근으로');
      expect(withJosa('코', '으로'), '코로');
      expect(withJosa('재물', '으로'), '재물로'); // ㄹ 받침
    });

    test('자리 채우기', () {
      expect(
        fillTemplate('{zone:이} 밝아요. {field} 쪽, {field:은}',
            zone: '광대', field: '사회적 힘'),
        '광대가 밝아요. 사회적 힘 쪽, 사회적 힘은',
      );
    });

    test('해시는 실행마다 같다 (FNV-1a 기준값)', () {
      expect(stableHash(''), 0x811c9dc5);
      expect(stableHash('a'), 0xe40c292c);
      expect(stableHash('foobar'), 0xbf9cf968);
    });
  });

  group('기준선', () {
    test('같은 날 같은 시간대의 측정은 중앙값 한 점으로 접는다', () {
      final t = DateTime(2026, 11, 10, 7, 30);
      final rs = [
        readingAt(t, metrics: faceMetrics(overrides: {'indang.dL': 1})),
        readingAt(t.add(const Duration(minutes: 1)),
            metrics: faceMetrics(overrides: {'indang.dL': 2})),
        readingAt(t.add(const Duration(minutes: 2)),
            metrics: faceMetrics(overrides: {'indang.dL': 9})),
        readingAt(DateTime(2026, 11, 10, 20, 0)),
      ];
      final points = dayPoints(rs);
      expect(points.map((p) => p.slot), [Slot.morning, Slot.evening]);
      expect(points.first.features['myeong.dL'], 2);
      expect(points.first.readingIds, hasLength(3));
    });

    test('좌우 부위는 평균한다', () {
      final f = palaceFeatures({'undereyeL.dL': -1, 'undereyeR.dL': -3});
      expect(f['namnyeo.dL'], -2);
      expect(f.containsKey('myeong.dL'), isFalse);
    });

    test('기록이 적으면 기본 산포가, 쌓이면 본인 산포가 이긴다', () {
      final history = morningHistory(10);
      final today = DayPoint.of([readingAt(DateTime(2026, 11, 20, 7, 30))]);
      final few = Baseline.build(
          current: today, points: dayPoints(history.take(2)));
      final many =
          Baseline.build(current: today, points: dayPoints(history));
      expect(few.days, 2);
      expect(many.days, 10);
      expect(many.sameSlot, isTrue);
      // 기본 산포 1.0, 본인 산포는 0.1 안팎
      expect(few.sigma['myeong.dL'], greaterThan(0.8));
      expect(many.sigma['myeong.dL'], lessThan(few.sigma['myeong.dL']!));
      expect(many.sigma['myeong.dL'], greaterThan(0.4)); // 하한보다는 크다
      expect(many.maturity(RuleParams.defaults), 1.0);
      expect(few.maturity(RuleParams.defaults), closeTo(2 / 7, 1e-9));
    });

    test('같은 시간대 기록이 3일 미만이면 다른 시간대도 쓴다', () {
      final rs = [
        readingAt(DateTime(2026, 11, 10, 7, 30)),
        readingAt(DateTime(2026, 11, 11, 20, 0)),
        readingAt(DateTime(2026, 11, 12, 20, 0)),
      ];
      final today = DayPoint.of([readingAt(DateTime(2026, 11, 13, 7, 30))]);
      final b = Baseline.build(current: today, points: dayPoints(rs));
      expect(b.points, 3);
      expect(b.sameSlot, isFalse);
      expect(b.typeWeight, 0.7);
    });

    test('비교 대상: 오늘 앞선 시간대 → 같은 시간대 → 다른 시간대', () {
      final morning = readingAt(DateTime(2026, 11, 13, 7, 30));
      final evening = readingAt(DateTime(2026, 11, 13, 20, 0));
      final old = [
        readingAt(DateTime(2026, 11, 10, 20, 0)),
        readingAt(DateTime(2026, 11, 11, 7, 30)),
      ];
      final eveningRef = pickFlowRef(
          DayPoint.of([evening]), dayPoints([...old, morning]))!;
      expect(eveningRef.type, RefType.intraday);
      final morningRef = pickFlowRef(DayPoint.of([morning]), dayPoints(old))!;
      expect(morningRef.type, RefType.sameSlot);
      expect(morningRef.gapDays, 2);
      final cross = pickFlowRef(DayPoint.of([morning]), dayPoints([old.first]))!;
      expect(cross.type, RefType.crossSlot);
      expect(cross.gapDays, 3);
      expect(pickFlowRef(DayPoint.of([morning]), const []), isNull);
    });

    test('운세일 사이의 날 수', () {
      expect(daysBetween('2026-10-30', '2026-11-02'), 3);
      expect(daysBetween('2026-11-02', '2026-11-02'), 0);
      expect(daysBetween('bad', '2026-11-02'), 0);
    });
  });

  group('풀이', () {
    final history = morningHistory(8); // 11/10 ~ 11/17
    final t = DateTime(2026, 11, 18, 7, 30);

    test('첫 기록은 판정하지 않는다', () {
      final r = readingAt(t);
      final it = interpret(reading: r, history: [r], now: t);
      expect(it.stage, ReadingStage.first);
      expect(it.palaces, isEmpty);
      expect(it.index, isNull);
      expect(it.confidence, 0);
      expect(it.text.headline, '첫 기록을 남겼어요');
    });

    test('평소와 같으면 평, 지수 50', () {
      final r = readingAt(t);
      final it = interpret(reading: r, history: history, now: t);
      expect(it.stage, ReadingStage.full);
      expect(it.palaces, hasLength(palaceDefs.length));
      expect(it.palaces.every((p) => p.color == GiColor.pyeong), isTrue);
      expect(it.index, 50);
      expect(it.text.headline, '평소와 같은 기색 · 무난한 하루');
      expect(it.text.luckyColor, isNull);
      expect(it.refType, RefType.sameSlot);
      expect(it.gapDays, 1);
      expect(it.text.flow, '어제 아침보다 주요 부위의 기색이 비슷해요.');
      expect(it.ruleVersion, kRuleVersion);
      expect(it.paramsVersion, 'p0.1');
    });

    test('인당이 밝아지면 명궁 황명, 직장 운이 오른다', () {
      final r = readingAt(t,
          metrics: faceMetrics(overrides: {'indang.dL': 3.0}));
      final it = interpret(reading: r, history: history, now: t);
      expect(it.palace('myeong')!.color, GiColor.hwangmyeong);
      expect(it.palace('jaebaek')!.color, GiColor.pyeong);
      // 명궁 가중치 0.25 × 점수 2 → 50 + 25 × 0.5
      expect(it.index, 63);
      expect(it.domainScores['career'], 1.0); // (관록궁 0 + 명궁 2) / 2
      expect(it.domainScores['wealth'], 0.0);
      expect(it.text.headline, '인당이 밝아요 · 전체 운과 의지에 좋은 흐름');
      expect(it.text.palaceLines.keys, ['myeong']);
      expect(it.text.flow, '어제 아침보다 주요 부위의 기색이 밝아졌어요.');
      final career =
          it.text.domains.firstWhere((d) => d.domain == Domain.career);
      expect(career.level, 4);
      expect(it.confidence, closeTo(0.9 * 0.9, 1e-9));
    });

    test('눈 밑이 어둡고 푸르면 남녀궁 청, 회복 조언과 행운 색이 붙는다', () {
      final r = readingAt(t,
          metrics: faceMetrics(overrides: {
            'undereyeL.dL': -3.0,
            'undereyeR.dL': -3.0,
            'undereyeL.db': -2.0,
            'undereyeR.db': -2.0,
          }));
      final it = interpret(reading: r, history: history, now: t);
      expect(it.palace('namnyeo')!.color, GiColor.cheong);
      expect(it.index, lessThan(50));
      expect(it.domainScores['health'], -0.5);
      expect(it.text.luckyColor, '흰색');
      expect(it.text.advice, contains('일찍 잠자리에'));
      expect(it.text.headline, startsWith('눈 밑에 푸른 기운'));
    });

    test('답변은 문장만 바꾸고 판정은 바꾸지 않는다', () {
      final r = readingAt(t,
          metrics: faceMetrics(overrides: {
            'undereyeL.dL': -3.0,
            'undereyeR.dL': -3.0,
          }));
      final plain = interpret(reading: r, history: history, now: t);
      final told = interpret(
        reading: r,
        history: history,
        now: t,
        context: const {'sleep': 'short', 'alcohol': true, 'unwell': false},
      );
      expect(jsonEncode([for (final p in told.palaces) p.toJson()]),
          jsonEncode([for (final p in plain.palaces) p.toJson()]));
      expect(told.index, plain.index);
      expect(told.domainScores, plain.domainScores);
      expect(told.templateIds, plain.templateIds);
      expect(told.contextUsed, ['sleep', 'alcohol']);
      expect(told.text.advice, contains('잠이 부족했다고'));
      expect(plain.contextUsed, isEmpty);
      expect(plain.text.advice, isNot(contains('잠이 부족했다고')));
    });

    test('같은 아침에 여러 번 재면 중앙값으로 풀이한다', () {
      final first = readingAt(t,
          metrics: faceMetrics(overrides: {'indang.dL': 3.0}));
      final second = readingAt(t.add(const Duration(minutes: 1)));
      final third = readingAt(t.add(const Duration(minutes: 2)));
      final it = interpret(
          reading: third, history: [...history, first, second], now: t);
      expect(it.readingIds, hasLength(3));
      expect(it.palace('myeong')!.color, GiColor.pyeong); // 튄 값 하나는 묻힌다
    });

    test('기준선을 만드는 중에는 가볍게 전한다', () {
      final r = readingAt(DateTime(2026, 11, 12, 7, 30));
      final it = interpret(reading: r, history: history.take(2).toList());
      expect(it.stage, ReadingStage.early);
      expect(it.baselineDays, 2);
      expect(it.text.notes.first, contains('기준선을 만드는 중이에요 (2/7일)'));
      expect(it.confidence, lessThan(0.6));
    });

    test('화장한 측정과 다른 엔진 버전은 기준선에서 뺀다', () {
      final r = readingAt(t);
      final noisy = [
        for (final h in history.take(4)) h,
        readingAt(DateTime(2026, 11, 14, 7, 30),
            metrics: faceMetrics(overrides: {'indang.dL': 9}),
            context: const {'makeup': true}),
        readingAt(DateTime(2026, 11, 15, 7, 30),
            metrics: faceMetrics(overrides: {'indang.dL': 9}),
            engineVersion: 'old'),
      ];
      final it = interpret(reading: r, history: noisy, now: t);
      expect(it.baselineDays, 4);
      expect(it.palace('myeong')!.color, GiColor.pyeong);
    });

    test('가려진 부위는 빼고 가중치를 다시 나눈다', () {
      final metrics = faceMetrics(overrides: {'nose.dL': 3.0})
        ..removeWhere((k, _) => k.startsWith('indang.'));
      final it = interpret(
          reading: readingAt(t, metrics: metrics), history: history, now: t);
      expect(it.palace('myeong'), isNull);
      expect(it.palace('jaebaek')!.color, GiColor.hwangmyeong);
      // 재백궁 0.15 × 2 ÷ (1 − 0.25) = 0.4 → 50 + 10
      expect(it.index, 60);
      expect(it.text.notes, contains('가려진 부위 1곳은 풀이에서 뺐어요.'));
    });

    test('같은 날 같은 시간대에는 같은 문장 틀을 고른다', () {
      final a = readingAt(t,
          metrics: faceMetrics(overrides: {'nose.dL': 3.0}));
      final b = readingAt(t.add(const Duration(minutes: 5)),
          metrics: faceMetrics(overrides: {'nose.dL': 3.2}));
      final ia = interpret(reading: a, history: history, now: t);
      final ib = interpret(reading: b, history: history, now: t);
      expect(ia.templateIds, ib.templateIds);
      expect(ia.text.palaceLines, ib.text.palaceLines);
    });

    test('저장 형식 왕복', () {
      final r = readingAt(t,
          metrics: faceMetrics(overrides: {'indang.dL': 3.0}));
      final it = interpret(reading: r, history: history, now: t);
      final back = Interpretation.fromJson(
          jsonDecode(jsonEncode(it.toJson())) as Map<String, dynamic>);
      expect(back.readingId, it.readingId);
      expect(back.createdAt, t);
      expect(back.slot, Slot.morning);
      expect(back.stage, ReadingStage.full);
      expect(back.refType, RefType.sameSlot);
      expect(back.refSlot, Slot.morning);
      expect(back.index, it.index);
      expect(back.palace('myeong')!.color, GiColor.hwangmyeong);
      expect(back.palace('myeong')!.stateZ['dL'],
          closeTo(it.palace('myeong')!.stateZ['dL']!, 1e-3));
      expect(back.text.headline, it.text.headline);
      expect(back.text.domains.map((d) => d.level),
          it.text.domains.map((d) => d.level));
      expect(back.templateIds, it.templateIds);
      expect(back.ruleVersion, kRuleVersion);
    });
  });

  group('규칙 숫자', () {
    test('저장 형식 왕복, 빠진 항목은 기본값', () {
      const d = RuleParams.defaults;
      final back = RuleParams.fromJson(
          jsonDecode(jsonEncode(d.toJson())) as Map<String, dynamic>);
      expect(back.toJson(), d.toJson());

      final partial = RuleParams.fromJson({
        'version': 'p0.2',
        'bright': 0.7,
        'traitPriors': {
          'wl': [1.3, 0.08],
        },
      });
      expect(partial.version, 'p0.2');
      expect(partial.bright, 0.7);
      expect(partial.red, d.red);
      expect(partial.palaceWeights, d.palaceWeights);
      expect(partial.traitPriors['wl'], [1.3, 0.08]);
      expect(partial.traitPriors['jaw'], d.traitPriors['jaw']);
    });

    test('묶음은 적힌 키만 바뀌고 나머지는 기본값이 남는다', () {
      const d = RuleParams.defaults;
      final p = RuleParams.fromJson({
        'palaceWeights': {'myeong': 0.3},
        'colorScores': {'am': -3},
        'priorSigma': {'dL': 1.5},
        'domainWeights': {
          'wealth': {'jaebaek': 0.7, 'bokdeok': 0.3},
        },
      });
      expect(p.palaceWeights['myeong'], 0.3);
      expect(p.palaceWeights['jaebaek'], d.palaceWeights['jaebaek']);
      expect(p.palaceWeights.keys.toSet(), d.palaceWeights.keys.toSet());
      expect(p.scoreOf(GiColor.am), -3);
      expect(p.scoreOf(GiColor.hwangmyeong), 2);
      expect(p.priorSigma['dL'], 1.5);
      expect(p.priorSigma['da'], d.priorSigma['da']);
      // 분야는 분야 단위로 바뀐다
      expect(p.domainWeights['wealth'], {'jaebaek': 0.7, 'bokdeok': 0.3});
      expect(p.domainWeights['career'], d.domainWeights['career']);
    });

    test('궁 가중치를 바꾸면 기색 지수가 따라 바뀐다', () {
      final t = DateTime(2026, 11, 18, 7, 30);
      final r = readingAt(t,
          metrics: faceMetrics(overrides: {'indang.dL': 3.0}));
      final it = interpret(
        reading: r,
        history: morningHistory(8),
        now: t,
        params: RuleParams.fromJson({
          'version': 'p-test',
          'palaceWeights': {'myeong': 0.5},
        }),
      );
      // 명궁 0.5 × 2 ÷ (0.5 + 0.75) = 0.8 → 50 + 20
      expect(it.index, 70);
      expect(it.paramsVersion, 'p-test');
    });

    test('궁 가중치의 합은 1', () {
      final sum = RuleParams.defaults.palaceWeights.values
          .fold<double>(0, (a, b) => a + b);
      expect(sum, closeTo(1.0, 1e-9));
      expect(RuleParams.defaults.palaceWeights.keys.toSet(),
          {for (final p in palaceDefs) p.id});
    });
  });

  group('얼굴 전체 색 (기록만 한다)', () {
    const jitterL = [0.2, -0.1, 0.0, 0.1, -0.2, 0.1, 0.0, -0.1];
    const gains = [1.0, 0.9, 1.1, 0.95, 1.05, 1.15, 0.9, 1.0];
    // 11/10 ~ 11/17: 얼굴 전체 밝기는 55 안팎, 카메라 노출은 날마다 제멋대로
    final history = [
      for (var d = 0; d < 8; d++)
        readingAt(
          DateTime(2026, 11, 10 + d, 7, 30),
          metrics: {
            ...faceMetrics(jitter: jitterL[d] / 2),
            ...globalMetrics(l: 55 + jitterL[d], gain: gains[d]),
          },
        ),
    ];
    final t = DateTime(2026, 11, 18, 7, 30);
    Reading today({double l = 55, double gain = 1}) => readingAt(t,
        metrics: {...faceMetrics(), ...globalMetrics(l: l, gain: gain)});

    test('노출과 무관하게 기준선 대비 변화를 남긴다', () {
      // 얼굴 전체가 3만큼 어두워졌고, 카메라는 오히려 밝게 찍었다
      final it = interpret(
          reading: today(l: 52, gain: 1.2), history: history, now: t);
      final g = it.global!;
      expect(g.normVersion, kExposureNormVersion);
      expect(g.values['L'], closeTo(52, 1e-4));
      expect(g.values['a'], closeTo(15, 1e-4));
      expect(g.stateZ['L'], lessThan(-2));
      expect(g.stateZ['a']!.abs(), lessThan(0.5));
      expect(g.flowZ['L'], lessThan(-1.5)); // 어제(54.9)보다도 어둡다
      // 평소와 같은 날은 노출이 달라도 0 근처
      final same = interpret(
          reading: today(gain: 0.85), history: history, now: t);
      expect(same.global!.stateZ['L']!.abs(), lessThan(0.3));
    });

    test('판정·지수·문장에는 들어가지 않는다', () {
      final normal = interpret(reading: today(), history: history, now: t);
      final dark =
          interpret(reading: today(l: 40), history: history, now: t);
      expect(dark.global!.stateZ['L'], lessThan(-5));
      expect(jsonEncode([for (final p in dark.palaces) p.toJson()]),
          jsonEncode([for (final p in normal.palaces) p.toJson()]));
      expect(dark.index, normal.index);
      expect(dark.flowScore, normal.flowScore);
      expect(dark.domainScores, normal.domainScores);
      expect(jsonEncode(dark.text.toJson()), jsonEncode(normal.text.toJson()));
      expect(dark.templateIds, normal.templateIds);
      expect(dark.confidence, normal.confidence);
    });

    test('배경 기준이 없는 측정에는 남기지 않는다', () {
      final it = interpret(
          reading: readingAt(t), history: morningHistory(8), now: t);
      expect(it.global, isNull);
      expect(it.toJson().containsKey('global'), isFalse);
      // 기준선에는 없고 오늘만 있으면 값만 남는다
      final only = interpret(
          reading: today(), history: morningHistory(8), now: t);
      expect(only.global!.values.keys, ['L', 'a', 'b']);
      expect(only.global!.stateZ, isEmpty);
      expect(only.palaces, hasLength(palaceDefs.length));
    });

    test('첫 측정에는 값만 남는다', () {
      final r = today();
      final it = interpret(reading: r, history: [r], now: t);
      expect(it.stage, ReadingStage.first);
      expect(it.global!.values['L'], closeTo(55, 1e-4));
      expect(it.global!.stateZ, isEmpty);
    });

    test('같은 아침에 여러 번 재면 보정값의 중앙값을 쓴다', () {
      final a = today(l: 52, gain: 0.9);
      final b = readingAt(t.add(const Duration(minutes: 1)),
          metrics: {...faceMetrics(), ...globalMetrics(l: 52.2, gain: 1.2)});
      final c = readingAt(t.add(const Duration(minutes: 2)),
          metrics: {...faceMetrics(), ...globalMetrics(l: 58, gain: 1.0)});
      final it = interpret(
          reading: c, history: [...history, a, b], now: t);
      expect(it.readingIds, hasLength(3));
      expect(it.global!.values['L'], closeTo(52.2, 1e-4));
    });

    test('저장 형식 왕복', () {
      final it = interpret(
          reading: today(l: 52, gain: 1.2), history: history, now: t);
      final back = Interpretation.fromJson(
          jsonDecode(jsonEncode(it.toJson())) as Map<String, dynamic>);
      expect(back.global!.normVersion, kExposureNormVersion);
      expect(back.global!.values['L'], closeTo(52, 1e-3));
      expect(back.global!.stateZ['L'],
          closeTo(it.global!.stateZ['L']!, 1e-3));
      expect(back.global!.flowZ.keys, it.global!.flowZ.keys);
      expect(back.ruleVersion, 'r0.2');
    });

    test('기본 산포: 기록이 적으면 초기 추정, 하한은 측정 잡음', () {
      final point = DayPoint.of([today()]);
      final few = Baseline.build(
          current: point, points: dayPoints(history.take(1)));
      expect(few.sigma['face.gL'], closeTo(kGlobalPriorSigma['gL']!, 1e-9));
      final many =
          Baseline.build(current: point, points: dayPoints(history));
      expect(many.center['face.gL'], closeTo(55, 0.11));
      expect(many.sigma['face.gL'],
          greaterThanOrEqualTo(kGlobalSigmaFloor['gL']!));
      expect(many.sigma['face.gL'], lessThan(kGlobalPriorSigma['gL']!));
    });
  });
}
