import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:gisaek/core/color.dart';
import 'package:gisaek/core/stats.dart';
import 'package:gisaek/features/analysis/exposure.dart';
import 'package:gisaek/features/history/csv_export.dart';
import 'package:gisaek/features/history/repeatability.dart';

import 'support/sample_readings.dart';

/// 선형 빛 양(0~1) → 8비트 sRGB 값.
double encode(double c) =>
    255 * (c <= 0.0031308 ? 12.92 * c : 1.055 * math.pow(c, 1 / 2.4) - 0.055);

/// 실제 기기에서 한 자리에서 연속 측정한 값 (2026-11-02, 5회, 엔진 p0.2).
///
/// 측정값은 저장소에 올리지 않는다: 이 PC의 test/local/ 에만 둔다 (.gitignore).
/// 줄마다 face.L, face.a, face.b, 배경 R, G, B. 파일이 없으면 해당 테스트를 건너뛴다.
const realSessionPath = 'test/local/real_session.csv';

List<List<double>> loadRealSession() {
  final file = File(realSessionPath);
  if (!file.existsSync()) return const [];
  return [
    for (final line in file.readAsLinesSync())
      if (line.trim().isNotEmpty && !line.trimLeft().startsWith('#'))
        [for (final v in line.split(',')) double.parse(v.trim())],
  ];
}

void main() {
  final realSession = loadRealSession();

  group('색 변환', () {
    test('소수 입력 변환은 8비트 변환과 같다', () {
      final out = List<double>.filled(3, 0);
      for (final c in [
        [200, 160, 140],
        [128, 128, 128],
        [12, 240, 77],
      ]) {
        rgbToLab(c[0], c[1], c[2], out);
        final (l, a, b) =
            srgbToLab(c[0].toDouble(), c[1].toDouble(), c[2].toDouble());
        expect(l, closeTo(out[0], 1e-9));
        expect(a, closeTo(out[1], 1e-9));
        expect(b, closeTo(out[2], 1e-9));
      }
    });
  });

  group('노출 보정', () {
    // 장면: 피부와 회색 벽. 카메라가 빛을 k배로 받았을 때의 기록값.
    (double, double, double)? shot(double k, {double skin = 1}) {
      final (l, a, b) = srgbToLab(
          encode(k * skin * 0.45), encode(k * skin * 0.30), encode(k * skin * 0.22));
      final bg = encode(k * 0.30);
      return normalizeFaceColor(
          faceL: l, faceA: a, faceB: b, bgR: bg, bgG: bg, bgB: bg);
    }

    test('노출이 달라도 같은 장면이면 같은 값', () {
      final base = shot(1)!;
      for (final k in [0.7, 0.85, 1.2, 1.4]) {
        final n = shot(k)!;
        expect(n.$1, closeTo(base.$1, 1e-6), reason: 'L k=$k');
        expect(n.$2, closeTo(base.$2, 1e-6), reason: 'a k=$k');
        expect(n.$3, closeTo(base.$3, 1e-6), reason: 'b k=$k');
      }
      // 보정하지 않으면 밝기만이 아니라 붉은기·노란기 수치도 함께 변한다
      final (l1, a1, _) =
          srgbToLab(encode(0.45), encode(0.30), encode(0.22));
      final (l2, a2, _) = srgbToLab(
          encode(1.2 * 0.45), encode(1.2 * 0.30), encode(1.2 * 0.22));
      expect(l2 - l1, greaterThan(3));
      expect(a2 - a1, greaterThan(0.5));
    });

    test('얼굴만 실제로 어두워진 것은 지우지 않는다', () {
      final base = shot(1)!;
      final darker = shot(1, skin: 0.9)!;
      expect(darker.$1, lessThan(base.$1 - 2));
      // 카메라가 그 장면을 더 밝게 찍었어도 마찬가지다
      final darkerBright = shot(1.3, skin: 0.9)!;
      expect(darkerBright.$1, closeTo(darker.$1, 1e-6));
    });

    test('배경이 기준 밝기면 값이 그대로다', () {
      final v = encode(lToY(kRefBackgroundL));
      final n = normalizeFaceColor(
          faceL: 55, faceA: 15, faceB: 20, bgR: v, bgG: v, bgB: v)!;
      expect(n.$1, closeTo(55, 1e-4));
      expect(n.$2, closeTo(15, 1e-4));
      expect(n.$3, closeTo(20, 1e-4));
    });

    test('너무 어둡거나 날아간 배경은 기준으로 쓰지 않는다', () {
      expect(exposureScale(20, 20, 20), isNull); // L* 약 6
      expect(exposureScale(252, 252, 252), isNull); // L* 약 99
      expect(exposureScale(128, 128, 128), isNotNull);
    });

    test('실측 5회: 측정 간 변동이 줄어든다', () {
      final normalized = [
        for (final r in realSession)
          normalizeFaceColor(
              faceL: r[0],
              faceA: r[1],
              faceB: r[2],
              bgR: r[3],
              bgG: r[4],
              bgB: r[5])!,
      ];
      double sdOf(Iterable<double> xs) => sampleSd(xs);
      // 보정 전
      expect(sdOf(realSession.map((r) => r[0])), closeTo(1.000, 0.005));
      expect(sdOf(realSession.map((r) => r[1])), closeTo(0.252, 0.005));
      expect(sdOf(realSession.map((r) => r[2])), closeTo(0.296, 0.005));
      // 보정 후
      expect(sdOf(normalized.map((n) => n.$1)), closeTo(0.515, 0.01));
      expect(sdOf(normalized.map((n) => n.$2)), closeTo(0.053, 0.01));
      expect(sdOf(normalized.map((n) => n.$3)), closeTo(0.244, 0.01));
    }, skip: realSession.isEmpty ? '실측 자료($realSessionPath)가 이 PC에 없음' : false);
  });

  group('계산 지표', () {
    test('얼굴 양옆 배경이 있어야 계산한다 (배경 전체로는 계산하지 않는다)', () {
      expect(normalizedFace(globalMetrics()).keys,
          [kFaceLn, kFaceAn, kFaceBn]);
      expect(normalizedFace(const {'face.L': 55, 'face.a': 15, 'face.b': 20}),
          isEmpty);
      expect(
        normalizedFace(const {
          'face.L': 55,
          'face.a': 15,
          'face.b': 20,
          'light.bgR': 128,
          'light.bgG': 128,
          'light.bgB': 128,
        }),
        isEmpty,
      );
      final dark = {...globalMetrics(), 'light.sideR': 10.0, 'light.sideG': 10.0, 'light.sideB': 10.0};
      expect(normalizedFace(dark), isEmpty);
    });

    test('노출이 다른 두 측정의 보정값은 같다', () {
      final a = normalizedFace(globalMetrics(gain: 0.85));
      final b = normalizedFace(globalMetrics(gain: 1.2));
      expect(globalMetrics(gain: 1.2)['face.L']! -
          globalMetrics(gain: 0.85)['face.L']!, greaterThan(5));
      for (final k in [kFaceLn, kFaceAn, kFaceBn]) {
        expect(a[k], closeTo(b[k]!, 1e-6), reason: k);
      }
      expect(a[kFaceLn], closeTo(55, 1e-4));
      expect(a[kFaceAn], closeTo(15, 1e-4));
    });

    test('저장된 지표는 건드리지 않고 더하기만 한다', () {
      final m = globalMetrics();
      final all = withDerivedMetrics(m);
      expect(all.length, m.length + 3);
      for (final k in m.keys) {
        expect(all[k], m[k]);
      }
      const plain = {'face.L': 55.0};
      expect(identical(withDerivedMetrics(plain), plain), isTrue);
    });
  });

  group('반복성: 보정 전후', () {
    // 3일 동안 아침마다 3회 연속 측정. 얼굴은 날마다 조금 다르고(실제 변화),
    // 카메라 노출은 측정마다 제멋대로다(잡음).
    const dayL = [55.0, 56.5, 53.5];
    const gains = [0.92, 1.0, 1.1, 1.08, 0.9, 1.0, 0.95, 1.12, 1.02];
    final readings = [
      for (var d = 0; d < 3; d++)
        for (var i = 0; i < 3; i++)
          readingAt(
            DateTime(2026, 11, 10 + d, 7, 30 + i),
            metrics: globalMetrics(l: dayL[d], gain: gains[d * 3 + i]),
          ),
    ];

    test('보정한 얼굴 밝기는 측정 간 변동이 사라지고 일간 변동만 남는다', () {
      final report = computeRepeatability(readings);
      MetricRepeatability of(String k) =>
          report.metrics.firstWhere((m) => m.metric == k);
      final raw = of('face.L');
      final norm = of(kFaceLn);
      expect(raw.withinSd, greaterThan(1.0));
      expect(raw.verdict, RepeatVerdict.fail);
      expect(norm.withinSd, closeTo(0, 1e-6));
      expect(norm.dayToDaySd, closeTo(1.5, 1e-6));
      expect(norm.verdict, RepeatVerdict.pass);
      expect(norm.n, 9);
      expect(norm.burstSd.isNaN, isTrue); // 계산 지표에는 프레임 간 편차가 없다
      expect(report.keyResults.map((m) => m.metric),
          containsAll([kFaceLn, kFaceAn, kFaceBn]));
      // 배경 지표는 측정 조건이라 판정하지 않는다
      expect(of('light.sideR').verdict, RepeatVerdict.info);
    });

    test('측정값 CSV에 보정값 열이 들어간다', () {
      final csv = buildReadingsCsv(readings);
      final lines = csv.substring(1).trim().split('\r\n');
      final header = lines.first.split(',');
      expect(header, containsAll([kFaceLn, kFaceAn, kFaceBn, 'light.sideR']));
      final row = lines[1].split(',');
      expect(row, hasLength(header.length));
      expect(double.parse(row[header.indexOf(kFaceLn)]), closeTo(55, 1e-3));
    });
  });
}
