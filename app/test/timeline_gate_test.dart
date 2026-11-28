import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gisaek/core/face_geometry.dart';
import 'package:gisaek/core/frame_data.dart';
import 'package:gisaek/core/geometry.dart';
import 'package:gisaek/features/capture/quality_gate.dart';
import 'package:gisaek/features/timeline/slot_clock.dart';

void main() {
  group('슬롯과 운세일 (기상 07:00)', () {
    const clock = SlotClock();
    DateTime t(int d, int h, int m) => DateTime(2026, 11, d, h, m);

    test('경계 시각', () {
      expect(clock.slotOf(t(2, 6, 0)), Slot.morning);
      expect(clock.slotOf(t(2, 10, 59)), Slot.morning);
      expect(clock.slotOf(t(2, 11, 0)), Slot.midday);
      expect(clock.slotOf(t(2, 15, 59)), Slot.midday);
      expect(clock.slotOf(t(2, 16, 0)), Slot.evening);
      expect(clock.slotOf(t(2, 23, 30)), Slot.evening);
      expect(clock.slotOf(t(2, 1, 0)), Slot.evening);
      expect(clock.slotOf(t(2, 5, 59)), Slot.evening);
    });

    test('새벽 측정은 전날 운세일로 들어간다', () {
      expect(clock.dayKeyOf(t(2, 1, 0)), '2026-11-01');
      expect(clock.dayKeyOf(t(2, 5, 59)), '2026-11-01');
      expect(clock.dayKeyOf(t(2, 6, 0)), '2026-11-02');
      expect(clock.dayKeyOf(t(2, 23, 59)), '2026-11-02');
      expect(clock.dayKeyOf(DateTime(2026, 1, 1, 0, 30)), '2025-12-31');
    });

    test('기상 시각을 바꾸면 슬롯도 움직인다', () {
      const early = SlotClock(wakeMinutes: 5 * 60 + 30);
      expect(early.slotOf(t(2, 4, 30)), Slot.morning);
      expect(early.slotOf(t(2, 9, 29)), Slot.morning);
      expect(early.slotOf(t(2, 9, 30)), Slot.midday);
      expect(early.dayKeyOf(t(2, 4, 29)), '2026-11-01');
      const late = SlotClock(wakeMinutes: 30); // 00:30 기상 → 전날 23:30부터 아침
      expect(late.slotOf(t(2, 23, 45)), Slot.morning);
      expect(late.dayKeyOf(t(2, 23, 45)), '2026-11-03');
      expect(late.dayKeyOf(t(3, 0, 30)), '2026-11-03');
      expect(late.dayKeyOf(t(2, 23, 29)), '2026-11-02');
    });

    test('시진 표기', () {
      expect(sijinLabel(t(2, 7, 30)), '진시(07~09시)');
      expect(sijinLabel(t(2, 23, 10)), '자시(23~01시)');
      expect(sijinLabel(t(2, 0, 30)), '자시(23~01시)');
      expect(sijinLabel(t(2, 13, 0)), '미시(13~15시)');
      expect(sijinLabel(t(2, 22, 59)), '해시(21~23시)');
    });
  });

  group('품질 게이트', () {
    const good = LiveMeasure(
      faceCount: 1,
      faceWidthRatio: 0.55,
      yaw: 2,
      pitch: -3,
      roll: 1,
      smile: 0.05,
      leftEyeOpen: 0.9,
      rightEyeOpen: 0.85,
      meanLuma: 130,
      clipFraction: 0.001,
      sideLight: 0.05,
      motion: 0.01,
    );

    LiveMeasure tweak({
      double? faceWidthRatio,
      double? yaw,
      double? pitch,
      double? smile,
      double? eye,
      double? meanLuma,
      double? clip,
      double? side,
      double? motion,
      bool noMotion = false,
    }) =>
        LiveMeasure(
          faceCount: 1,
          faceWidthRatio: faceWidthRatio ?? good.faceWidthRatio,
          yaw: yaw ?? good.yaw,
          pitch: pitch ?? good.pitch,
          roll: good.roll,
          smile: smile ?? good.smile,
          leftEyeOpen: eye ?? good.leftEyeOpen,
          rightEyeOpen: good.rightEyeOpen,
          meanLuma: meanLuma ?? good.meanLuma,
          clipFraction: clip ?? good.clipFraction,
          sideLight: side ?? good.sideLight,
          motion: noMotion ? null : (motion ?? good.motion),
        );

    Map<Gate, bool> run(LiveMeasure m) =>
        {for (final g in evaluateGates(m)) g.gate: g.ok};

    test('좋은 조건은 모두 통과', () {
      expect(run(good).values, everyElement(isTrue));
      expect(evaluateGates(good).length, Gate.values.length);
    });

    test('얼굴이 없으면 모두 실패', () {
      final r = evaluateGates(LiveMeasure.noFace);
      expect(r.every((g) => !g.ok), isTrue);
      expect(r.first.message, isNotEmpty);
    });

    test('항목별 실패', () {
      expect(run(tweak(faceWidthRatio: 0.3))[Gate.distance], isFalse);
      expect(run(tweak(faceWidthRatio: 0.8))[Gate.distance], isFalse);
      expect(run(tweak(yaw: 12))[Gate.pose], isFalse);
      expect(run(tweak(pitch: -9))[Gate.pose], isFalse);
      expect(run(tweak(smile: 0.5))[Gate.expression], isFalse);
      expect(run(tweak(eye: 0.3))[Gate.expression], isFalse);
      expect(run(tweak(meanLuma: 50))[Gate.exposure], isFalse);
      expect(run(tweak(clip: 0.05))[Gate.exposure], isFalse);
      expect(run(tweak(side: 0.2))[Gate.sideLight], isFalse);
      expect(run(tweak(motion: 0.1))[Gate.stability], isFalse);
      expect(run(tweak(noMotion: true))[Gate.stability], isFalse);
    });

    // 바로 선 200×300 회색 프레임 (NV21, 회전 0)
    FrameData grayFrame({int leftY = 128, int rightY = 128}) {
      const w = 200, h = 300;
      final bytes = Uint8List(w * h * 3 ~/ 2)..fillRange(w * h, w * h * 3 ~/ 2, 128);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          bytes[y * w + x] = x < w / 2 ? leftY : rightY;
        }
      }
      return FrameData(
        bytes: bytes,
        width: w,
        height: h,
        bytesPerRow: w,
        format: PixelFormat.nv21,
        rotation: 0,
        mirrored: false,
      );
    }

    const face = FaceGeometry(
      left: 45,
      top: 80,
      width: 110,
      height: 150,
      contours: {
        Contour.leftCheek: [Vec2(130, 175)],
        Contour.rightCheek: [Vec2(70, 175)],
      },
    );

    test('실시간 측정: 밝기·크기·이동', () {
      final m = measureLive(grayFrame(), [face], null);
      expect(m.faceCount, 1);
      expect(m.faceWidthRatio, closeTo(110 / 200, 1e-9));
      expect(m.meanLuma, closeTo(128, 1e-9));
      expect(m.clipFraction, 0);
      expect(m.sideLight, closeTo(0, 1e-9));
      expect(m.motion, isNull);
      const moved = FaceGeometry(left: 50, top: 80, width: 110, height: 150);
      expect(measureLive(grayFrame(), [moved], face).motion,
          closeTo(5 / 110, 1e-9));
    });

    test('실시간 측정: 측면광', () {
      final m = measureLive(grayFrame(leftY: 90, rightY: 150), [face], null);
      expect(m.sideLight, closeTo(60 / 150, 1e-9));
      expect(run(m)[Gate.sideLight], isFalse);
    });
  });
}
