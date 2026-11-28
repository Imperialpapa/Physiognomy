import 'package:flutter_test/flutter_test.dart';
import 'package:gisaek/core/face_geometry.dart';
import 'package:gisaek/features/analysis/engine.dart';
import 'package:gisaek/features/analysis/zones.dart';
import 'package:image/image.dart' as img;

import 'support/synthetic_face.dart';

void main() {
  final skinLab = labOf(skin);
  final darkLab = labOf(darkSkin);
  final lipLab = labOf(lipColor);

  FrameAnalysis analyze(SyntheticFace f, {int rotation = 270, bool mirrored = false}) =>
      analyzeFrame(CapturedFrame(
        frame: encodeNv21(f.pixels, rotation: rotation, mirrored: mirrored),
        face: f.geometry,
        timeMs: 0,
      ));

  group('합성 얼굴 분석', () {
    final face = buildSyntheticFace();
    late final FrameAnalysis base = analyze(face);

    test('모든 부위에 충분한 피부 화소가 있다', () {
      for (final z in zoneDefs) {
        expect(base.zoneCounts[z.id], greaterThanOrEqualTo(kMinZonePixels),
            reason: z.id);
        expect(base.metrics.containsKey('${z.id}.L'), isTrue, reason: z.id);
      }
    });

    test('얼굴 전체 색은 피부색과 같다', () {
      expect(base.metrics['face.L'], closeTo(skinLab[0], 1.0));
      expect(base.metrics['face.a'], closeTo(skinLab[1], 1.5));
      expect(base.metrics['face.b'], closeTo(skinLab[2], 1.5));
    });

    test('피사체 왼쪽 누당만 어둡다 (좌우 판정)', () {
      final expected = darkLab[0] - skinLab[0];
      expect(base.metrics['undereyeL.dL'], closeTo(expected, 1.5));
      expect(base.metrics['undereyeR.dL'], closeTo(0, 1.0));
    });

    test('입술은 붉고, 준두에는 하이라이트가 있다', () {
      expect(base.metrics['lips.a']!, closeTo(lipLab[1], 2.5));
      expect(base.metrics['lips.da']!, greaterThan(10));
      final shine = base.metrics['nose.shine']!;
      expect(shine, greaterThan(0.08));
      expect(shine, lessThan(0.35));
      expect(base.metrics['cheekL.shine'], 0);
    });

    test('형태 지표가 도형 치수와 맞다', () {
      expect(base.metrics['shape.mouthW'], closeTo(140 / 160, 0.02));
      expect(base.metrics['shape.noseLen'], closeTo(104 / 160, 0.02));
      expect(base.metrics['shape.faceLen'], closeTo(320 / 160, 0.03));
      expect(base.metrics['shape.earL'], closeTo(24 / 64, 0.02));
      expect(base.metrics['shape.earR'], closeTo(24 / 64, 0.02));
      expect(base.metrics['shape.mouthAngle'], closeTo(0, 1.0));
      expect(base.metrics['shape.browGap'], closeTo(70 / 160, 0.02));
      expect(base.metrics['prob.eyeL'], 0.95);
      expect(base.metrics['prob.eyeR'], 0.9);
    });

    test('조명: 배경은 회색, 좌우 볼 밝기 차 없음', () {
      expect(base.metrics['light.bgR'], closeTo(128, 2));
      expect(base.metrics['light.bgG'], closeTo(128, 2));
      expect(base.metrics['light.bgB'], closeTo(128, 2));
      expect(base.metrics['light.lrRel'], closeTo(0, 0.01));
      expect(base.quality, greaterThan(0.85));
    });

    test('버퍼 회전과 무관하게 같은 결과', () {
      for (final rot in [0, 90, 180]) {
        final other = analyze(face, rotation: rot);
        for (final k in keyMetrics) {
          expect(other.metrics[k], closeTo(base.metrics[k]!, 0.35),
              reason: 'rotation $rot, $k');
        }
      }
    });

    test('거울상 원본도 피사체 기준 좌우가 같다', () {
      final m = buildSyntheticFace(mirrored: true);
      final r = analyze(m, mirrored: true);
      expect(r.metrics['undereyeL.dL'], closeTo(base.metrics['undereyeL.dL']!, 0.5));
      expect(r.metrics['undereyeR.dL'], closeTo(0, 1.0));
      for (final k in keyMetrics) {
        expect(r.metrics[k], closeTo(base.metrics[k]!, 0.5), reason: k);
      }
    });

    test('기울어진 얼굴(6°)도 정렬해서 같은 값을 낸다', () {
      final tilted = analyze(buildSyntheticFace(rollDeg: 6));
      for (final k in [
        'face.L',
        'undereyeL.dL',
        'undereyeR.dL',
        'nose.dL',
        'lips.da',
        'shape.mouthW',
        'shape.noseLen',
      ]) {
        expect(tilted.metrics[k], closeTo(base.metrics[k]!, 0.6), reason: k);
      }
    });

    test('같은 입력은 같은 결과 (결정적)', () {
      final again = analyze(face);
      expect(again.metrics, base.metrics);
    });
  });

  group('부위 사각형은 얼굴 윤곽 안에 놓인다', () {
    double coverage(FrameAnalysis a, String id) {
      final r = a.zoneRects[id]!;
      final w = r[2].floor() - r[0].ceil() + 1;
      final h = r[3].floor() - r[1].ceil() + 1;
      return w <= 0 || h <= 0 ? 0 : a.zoneCounts[id]! / (w * h);
    }

    // p0.1에서 기기 측정 시 피부로 덮인 비율이 6~48%로 흔들렸던 부위
    const fragile = ['forehead', 'foreheadL', 'foreheadR', 'jawL', 'jawR'];

    for (final (name, contourTop) in [
      ('기본 얼굴', null),
      ('윤곽 위쪽이 눈썹 바로 위에서 끝나는 얼굴', 430.0),
    ]) {
      test(name, () {
        final a = analyze(buildSyntheticFace(faceContourTopY: contourTop));
        for (final id in fragile) {
          expect(coverage(a, id), greaterThan(0.9), reason: id);
          expect(a.zoneCounts[id], greaterThanOrEqualTo(kMinZonePixels),
              reason: id);
        }
        // 이마는 인당과, 턱 옆은 턱(가운데)과 겹치지 않는다
        final z = a.zoneRects;
        expect(z['forehead']![3], lessThanOrEqualTo(z['indang']![1]));
        expect(z['jawL']![2], lessThanOrEqualTo(z['chin']![0]));
        expect(z['jawR']![0], greaterThanOrEqualTo(z['chin']![2]));
        // 고른 피부라 이마 상대 밝기는 0 근처 (가장자리 머리카락·배경이 섞이지 않음)
        expect(a.metrics['forehead.dL'], closeTo(0, 1.0));
      });
    }
  });

  group('연속 3장 묶음', () {
    test('같은 프레임 3장 → 중앙값은 그대로, 프레임 간 편차 0', () {
      final f = buildSyntheticFace();
      final frame = encodeNv21(f.pixels, rotation: 270);
      final cf = CapturedFrame(frame: frame, face: f.geometry, timeMs: 0);
      final single = analyzeFrame(cf);
      final burst = analyzeBurst([cf, cf, cf]);
      expect(burst.framesUsed, 3);
      expect(burst.metrics['face.L'], single.metrics['face.L']);
      expect(burst.spread['face.L'], 0);
      final crop = img.decodeJpg(burst.cropJpg)!;
      expect(crop.width, kCropSize);
      expect(crop.height, kCropSize);
      expect(img.decodeJpg(burst.overlayJpg), isNotNull);
    });

    test('윤곽이 없는 프레임은 건너뛰고 경고를 남긴다', () {
      final f = buildSyntheticFace();
      final frame = encodeNv21(f.pixels, rotation: 270);
      final g = f.geometry;
      final good = CapturedFrame(frame: frame, face: g, timeMs: 0);
      final bad = CapturedFrame(
        frame: frame,
        face: FaceGeometry(
            left: g.left, top: g.top, width: g.width, height: g.height),
        timeMs: 0,
      );
      final burst = analyzeBurst([good, bad, good]);
      expect(burst.framesUsed, 2);
      expect(burst.warnings, isNotEmpty);
      expect(() => analyzeBurst([bad]), throwsA(isA<AnalysisException>()));
    });
  });
}
