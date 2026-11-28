import 'package:flutter_test/flutter_test.dart';
import 'package:gisaek/features/physiognomy/innate.dart';
import 'package:gisaek/features/reading/rules.dart';

import 'support/sample_readings.dart';

/// 기준값 한가운데의 얼굴. [overrides]로 일부만 바꾼다.
Map<String, double> shape([Map<String, double> overrides = const {}]) => {
      'shape.faceW_cheek': 2.268, // ÷ faceLen 1.8 = 1.26
      'shape.faceW_mouth': 2.268 * 0.84,
      'shape.faceLen': 1.8,
      'shape.noseLen': 1.8 * 0.53 / 1.53, // 중정 ÷ 하정 = 0.53
      'shape.noseW': 0.52,
      'shape.mouthW': 0.80,
      'shape.browGap': 0.42,
      'shape.browH': 0.40,
      'shape.earL': 0.30,
      'shape.earR': 0.30,
      ...overrides,
    };

InnateReading innateOf(Map<String, double> metrics) =>
    computeInnate([readingAt(DateTime(2026, 11, 18, 7, 30), metrics: metrics)]);

void main() {
  test('기준값 한가운데면 모두 알맞은 편이고 얼굴형은 고르다', () {
    final r = innateOf(shape());
    expect(r.traits.map((t) => t.def.id),
        ['samjeong', 'browGap', 'browH', 'eye', 'noseW', 'mouthW', 'jaw']);
    expect(r.traits.every((t) => t.level == TraitLevel.mid), isTrue);
    expect(r.values['wl'], closeTo(1.26, 1e-9));
    expect(r.values['samjeong'], closeTo(0.53, 1e-9));
    expect(r.balanced, isTrue);
    expect(r.readings, 1);
    expect(r.days, 1);
    expect(r.ruleVersion, kRuleVersion);
  });

  test('얼굴형: 폭÷길이와 턱 폭으로 가른다', () {
    // 길고 갸름하다
    expect(innateOf(shape({'shape.faceLen': 2.1})).faceType, FaceType.wood);
    // 턱이 넓고 길이는 보통
    expect(
        innateOf(shape({'shape.faceW_mouth': 2.268 * 0.92})).faceType,
        FaceType.metal);
    // 폭도 턱도 넓다
    final earth = innateOf(shape({
      'shape.faceW_cheek': 2.52, // ÷ 1.8 = 1.40
      'shape.faceW_mouth': 2.52 * 0.92,
    }));
    expect(earth.faceType, FaceType.earth);
    expect(earth.balanced, isFalse);
    // 폭이 넓고 턱은 보통
    expect(
        innateOf(shape({
          'shape.faceW_cheek': 2.52,
          'shape.faceW_mouth': 2.52 * 0.84,
        })).faceType,
        FaceType.water);
  });

  test('점수가 가까운 형은 보조형으로 붙인다', () {
    final r = innateOf(shape({
      'shape.faceW_cheek': 2.52,
      'shape.faceW_mouth': 2.52 * 0.90,
    }));
    expect(r.faceType, FaceType.earth);
    expect(r.secondary, isNotNull);
  });

  test('부위별 풀이는 기준값 대비 크기로 고른다', () {
    final r = innateOf(shape({
      'shape.browGap': 0.55, // 넓다
      'shape.mouthW': 0.70, // 작다
    }));
    final brow = r.traits.firstWhere((t) => t.def.id == 'browGap');
    expect(brow.level, TraitLevel.high);
    expect(brow.label, '넓은 편');
    expect(brow.text, contains('도량이 넓고'));
    final mouth = r.traits.firstWhere((t) => t.def.id == 'mouthW');
    expect(mouth.level, TraitLevel.low);
    expect(mouth.label, '작은 편');
  });

  test('풀이 문장은 긍정·중립만 쓴다', () {
    const banned = ['나쁜', '흉', '박복', '불운', '인색', '고집이 세', '외로'];
    for (final def in traitDefs) {
      expect(def.labels, hasLength(3));
      expect(def.texts, hasLength(3));
      for (final text in def.texts) {
        for (final word in banned) {
          expect(text.contains(word), isFalse, reason: '$word: $text');
        }
      }
    }
  });

  test('날짜별 중앙값의 중앙값을 써서 하루의 튄 값을 누른다', () {
    final rs = [
      readingAt(DateTime(2026, 11, 16, 7, 30), metrics: shape()),
      readingAt(DateTime(2026, 11, 17, 7, 30), metrics: shape()),
      // 하루는 다섯 번 쟀고 모두 미간이 넓게 나왔다
      for (var i = 0; i < 5; i++)
        readingAt(DateTime(2026, 11, 18, 7, 30 + i),
            metrics: shape({'shape.browGap': 0.60})),
    ];
    final r = computeInnate(rs);
    expect(r.readings, 7);
    expect(r.days, 3);
    expect(r.values['browGap'], 0.42);
  });

  test('품질이 낮은 측정과 옛 엔진 측정은 쓰지 않는다', () {
    final rs = [
      readingAt(DateTime(2026, 11, 16, 7, 30),
          metrics: shape({'shape.browGap': 0.9}), engineVersion: 'old'),
      readingAt(DateTime(2026, 11, 17, 7, 30),
          metrics: shape({'shape.browGap': 0.9}), quality: 0.3),
      readingAt(DateTime(2026, 11, 18, 7, 30), metrics: shape()),
    ];
    final r = computeInnate(rs);
    expect(r.readings, 1);
    expect(r.values['browGap'], 0.42);
    expect(computeInnate(const []).isEmpty, isTrue);
  });

  test('재료가 빠진 항목은 풀이에서 뺀다', () {
    final metrics = shape()
      ..remove('shape.noseLen')
      ..remove('shape.earL')
      ..remove('shape.earR');
    final r = innateOf(metrics);
    expect(r.traits.map((t) => t.def.id), isNot(contains('samjeong')));
    expect(r.traits.map((t) => t.def.id), isNot(contains('eye')));
    expect(r.faceType, isNotNull);
  });

  test('기준값을 바꾸면 판정이 따라 바뀐다', () {
    final params = RuleParams.fromJson({
      'traitPriors': {
        'browGap': [0.30, 0.05],
      },
    });
    final r = computeInnate(
        [readingAt(DateTime(2026, 11, 18, 7, 30), metrics: shape())],
        params: params);
    expect(r.traits.firstWhere((t) => t.def.id == 'browGap').level,
        TraitLevel.high);
  });
}
