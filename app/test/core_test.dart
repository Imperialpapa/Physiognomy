import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gisaek/core/color.dart';
import 'package:gisaek/core/frame_data.dart';
import 'package:gisaek/core/geometry.dart';
import 'package:gisaek/core/stats.dart';

import 'support/synthetic_face.dart';

void main() {
  group('색 변환', () {
    List<double> lab(int r, int g, int b) {
      final out = List<double>.filled(3, 0);
      rgbToLab(r, g, b, out);
      return out;
    }

    test('흰색·검정·회색', () {
      final w = lab(255, 255, 255);
      expect(w[0], closeTo(100, 0.01));
      expect(w[1], closeTo(0, 0.01));
      expect(w[2], closeTo(0, 0.01));
      expect(lab(0, 0, 0), everyElement(closeTo(0, 1e-9)));
      final g = lab(128, 128, 128);
      expect(g[0], closeTo(53.585, 0.01));
      expect(g[1], closeTo(0, 0.01));
      expect(g[2], closeTo(0, 0.01));
    });

    test('순수 빨강 (참고값 53.24, 80.09, 67.20)', () {
      final r = lab(255, 0, 0);
      expect(r[0], closeTo(53.24, 0.05));
      expect(r[1], closeTo(80.09, 0.05));
      expect(r[2], closeTo(67.20, 0.05));
    });

    test('L* → Y 역변환', () {
      expect(lToY(lab(128, 128, 128)[0]), closeTo(srgb8ToLinear(128), 1e-6));
      expect(lToY(100), closeTo(1, 1e-9));
      expect(lToY(5), closeTo(5 / (24389 / 27), 1e-9));
    });

    test('YUV(JFIF) 왕복 오차 ±1', () {
      for (final c in [
        [128, 128, 128],
        [200, 160, 140],
        [10, 200, 30],
        [250, 5, 120],
      ]) {
        final (y, u, v) = rgbToYuv(c[0], c[1], c[2]);
        final p = yuvToRgbPacked(y, u, v);
        expect(packedR(p), closeTo(c[0], 1));
        expect(packedG(p), closeTo(c[1], 1));
        expect(packedB(p), closeTo(c[2], 1));
      }
    });
  });

  group('기하', () {
    test('볼록 껍질: 안쪽 점과 중복 점은 빠진다', () {
      final hull = convexHull(const [
        Vec2(0, 0),
        Vec2(10, 0),
        Vec2(10, 10),
        Vec2(0, 10),
        Vec2(5, 5),
        Vec2(3, 7),
        Vec2(10, 10),
        Vec2(5, 0), // 변 위의 점
      ]);
      expect(hull.length, 4);
      expect(insideConvex(hull, 5, 5), isTrue);
      expect(insideConvex(hull, 10, 5), isTrue); // 경계
      expect(insideConvex(hull, 11, 5), isFalse);
      expect(insideConvex(hull.reversed.toList(), 5, 5), isTrue);
    });

    test('높이별 가로 구간', () {
      final tri = convexHull(const [Vec2(0, 0), Vec2(10, 10), Vec2(-10, 10)]);
      final (lo, hi) = convexSpanAt(tri, 5)!;
      expect(lo, closeTo(-5, 1e-9));
      expect(hi, closeTo(5, 1e-9));
      expect(convexSpanAt(tri, 11), isNull);
    });

    test('아핀 합성과 역변환', () {
      const a = Affine2(2, 1, 3, -1, 4, 5);
      const b = Affine2(0, -1, 7, 1, 0, -2);
      const p = Vec2(1.5, -2.25);
      final ab = a.then(b).apply(p);
      final step = b.apply(a.apply(p));
      expect(ab.x, closeTo(step.x, 1e-9));
      expect(ab.y, closeTo(step.y, 1e-9));
      final back = a.inverse().apply(a.apply(p));
      expect(back.x, closeTo(p.x, 1e-9));
      expect(back.y, closeTo(p.y, 1e-9));
    });

    test('바로 세운 좌표 → 버퍼 좌표 (W=4, H=3)', () {
      // 90°: 버퍼를 시계 방향으로 돌리면 바로 섬 → 바로 선 영상의 왼쪽 위 = 버퍼 왼쪽 아래
      var m = uprightToBuffer(90, 4, 3);
      expect(m.apply(const Vec2(0, 0)).toJson(), [0, 2]);
      expect(m.apply(const Vec2(2, 3)).toJson(), [3, 0]);
      // 270°: 바로 선 영상의 왼쪽 위 = 버퍼 오른쪽 위
      m = uprightToBuffer(270, 4, 3);
      expect(m.apply(const Vec2(0, 0)).toJson(), [3, 0]);
      expect(m.apply(const Vec2(2, 3)).toJson(), [0, 2]);
      m = uprightToBuffer(180, 4, 3);
      expect(m.apply(const Vec2(0, 0)).toJson(), [3, 2]);
      expect(uprightToBuffer(0, 4, 3).apply(const Vec2(1, 2)).toJson(), [1, 2]);
    });
  });

  group('프레임 표본 (NV21)', () {
    // 바로 선 64×48 영상: 4분면을 서로 다른 색으로
    const w = 64, h = 48;
    final colors = [rgb(220, 40, 40), rgb(40, 200, 60), rgb(30, 60, 220), rgb(240, 240, 240)];
    final upright = Int32List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        upright[y * w + x] = colors[(y < h / 2 ? 0 : 2) + (x < w / 2 ? 0 : 1)];
      }
    }

    for (final rot in [0, 90, 180, 270]) {
      test('회전 $rot°: 바로 선 좌표로 원래 색을 읽는다', () {
        final f = encodeNv21(upright, width: w, height: h, rotation: rot);
        expect(f.hasValidLength, isTrue);
        expect(f.uprightWidth, w);
        expect(f.uprightHeight, h);
        final probes = {
          (12.0, 10.0): colors[0],
          (50.0, 10.0): colors[1],
          (12.0, 38.0): colors[2],
          (50.0, 38.0): colors[3],
        };
        probes.forEach((pt, c) {
          final got = f.rgbAtUpright(pt.$1, pt.$2);
          expect(packedR(got), closeTo(packedR(c), 3), reason: '$pt');
          expect(packedG(got), closeTo(packedG(c), 3), reason: '$pt');
          expect(packedB(got), closeTo(packedB(c), 3), reason: '$pt');
          final b = f.toBuffer.apply(Vec2(pt.$1, pt.$2));
          final bi = f.sampleRgbBilinear(b.x, b.y);
          expect(packedG(bi), closeTo(packedG(c), 3), reason: 'bilinear $pt');
        });
        expect(f.lumaAtUpright(-5, 3), -1);
      });
    }

    test('길이가 모자란 버퍼는 무효', () {
      final f = FrameData(
        bytes: Uint8List(100),
        width: 64,
        height: 48,
        bytesPerRow: 64,
        format: PixelFormat.nv21,
        rotation: 0,
        mirrored: false,
      );
      expect(f.hasValidLength, isFalse);
    });

    test('BGRA 표본', () {
      final bytes = Uint8List(4 * 2 * 4); // 2×4, stride 8
      bytes.setAll(0, [10, 20, 30, 255, 40, 50, 60, 255]);
      final f = FrameData(
        bytes: bytes,
        width: 2,
        height: 4,
        bytesPerRow: 8,
        format: PixelFormat.bgra8888,
        rotation: 0,
        mirrored: true,
      );
      expect(f.hasValidLength, isTrue);
      expect(f.rgbAtBuffer(0, 0), rgb(30, 20, 10));
      final mid = f.sampleRgbBilinear(0.5, 0);
      expect(packedR(mid), 45);
      expect(packedB(mid), 25);
    });
  });

  group('통계', () {
    test('중앙값·분위수', () {
      expect(median([3, 1, 2]), 2);
      expect(median([4, 1, 2, 3]), 2.5);
      expect(median(<double>[]).isNaN, isTrue);
      expect(quantile([1, 2, 3, 4], 0.5), 2.5);
      expect(quantile([1, 2, 3, 4], 0), 1);
      expect(quantile([1, 2, 3, 4], 1), 4);
    });

    test('표준편차·MAD', () {
      expect(sampleSd([2, 4, 4, 4, 5, 5, 7, 9]), closeTo(2.13809, 1e-5));
      expect(sampleSd([1]).isNaN, isTrue);
      expect(mad([1, 1, 2, 2, 4, 6, 9]), 1);
      expect(robustSd([1, 1, 2, 2, 4, 6, 9]), closeTo(1.4826, 1e-9));
    });

    test('합동 표준편차', () {
      final r = pooledWithinSd([
        [1, 2, 3],
        [10, 12],
        [7], // 1개짜리 집단은 무시
      ]);
      expect(r.df, 3);
      expect(r.sd, closeTo(1.1547, 1e-4));
      expect(pooledWithinSd([
        [5],
      ]).sd.isNaN, isTrue);
    });
  });
}
