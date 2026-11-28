import 'dart:math' as math;

import '../../core/face_geometry.dart';
import '../../core/frame_data.dart';

// 촬영 품질 게이트. 설계서 4.1절의 초기값.

class GateThresholds {
  const GateThresholds({
    this.minFaceWidthRatio = 0.45,
    this.maxFaceWidthRatio = 0.65,
    this.maxAngleDeg = 8,
    this.maxSmile = 0.3,
    this.minEyeOpen = 0.6,
    this.minLuma = 70,
    this.maxLuma = 200,
    this.maxClipFraction = 0.02,
    this.maxSideLight = 0.15,
    this.maxMotion = 0.03,
  });

  /// 얼굴 폭 / 화면 폭.
  final double minFaceWidthRatio;
  final double maxFaceWidthRatio;

  /// yaw / pitch / roll 각각 허용 범위 (±도).
  final double maxAngleDeg;
  final double maxSmile;
  final double minEyeOpen;

  /// 얼굴 평균 밝기 (Y, 0~255) 허용 범위와 하이라이트 클리핑 비율.
  final double minLuma;
  final double maxLuma;
  final double maxClipFraction;

  /// 좌우 볼 밝기 차 / 밝은 쪽 밝기.
  final double maxSideLight;

  /// 이전 프레임 대비 얼굴 중심 이동량 / 얼굴 폭.
  final double maxMotion;
}

enum Gate {
  face('얼굴'),
  distance('거리'),
  pose('정면'),
  expression('표정'),
  exposure('노출'),
  sideLight('측광'),
  stability('흔들림');

  const Gate(this.label);
  final String label;
}

class GateStatus {
  const GateStatus(this.gate, this.ok, this.message);

  final Gate gate;
  final bool ok;
  final String message;
}

/// 프레임 한 장에서 잰 실시간 지표 (게이트 판정 입력).
class LiveMeasure {
  const LiveMeasure({
    required this.faceCount,
    this.faceWidthRatio = 0,
    this.yaw,
    this.pitch,
    this.roll,
    this.smile,
    this.leftEyeOpen,
    this.rightEyeOpen,
    this.meanLuma = 0,
    this.clipFraction = 0,
    this.sideLight = 0,
    this.motion,
  });

  final int faceCount;
  final double faceWidthRatio;
  final double? yaw;
  final double? pitch;
  final double? roll;
  final double? smile;
  final double? leftEyeOpen;
  final double? rightEyeOpen;
  final double meanLuma;
  final double clipFraction;
  final double sideLight;

  /// 이전 프레임이 없으면 null (안정성 미확인).
  final double? motion;

  static const noFace = LiveMeasure(faceCount: 0);
}

/// 가장 큰 얼굴을 고른다.
FaceGeometry? largestFace(List<FaceGeometry> faces) {
  FaceGeometry? best;
  for (final f in faces) {
    if (best == null || f.width * f.height > best.width * best.height) best = f;
  }
  return best;
}

/// 프레임과 검출 결과로 실시간 지표를 잰다. 밝기는 버퍼에서 성기게 표본을 뽑아 계산한다.
LiveMeasure measureLive(
  FrameData frame,
  List<FaceGeometry> faces,
  FaceGeometry? previous,
) {
  final face = largestFace(faces);
  if (face == null) return LiveMeasure.noFace;

  // 얼굴 안쪽(가장자리·머리카락 제외) 격자 표본
  var sum = 0.0;
  var n = 0;
  var clipped = 0;
  const grid = 16;
  for (var j = 0; j < grid; j++) {
    final uy = face.top + face.height * (0.15 + 0.7 * (j + 0.5) / grid);
    for (var i = 0; i < grid; i++) {
      final ux = face.left + face.width * (0.2 + 0.6 * (i + 0.5) / grid);
      final y = frame.lumaAtUpright(ux, uy);
      if (y < 0) continue;
      sum += y;
      n++;
      if (y >= 250) clipped++;
    }
  }
  final meanLuma = n == 0 ? 0.0 : sum / n;
  final clip = n == 0 ? 1.0 : clipped / n;

  // 좌우 볼 밝기 (윤곽점이 없으면 상자 기준 위치)
  final lc = face.contour(Contour.leftCheek)?.first;
  final rc = face.contour(Contour.rightCheek)?.first;
  final cheekY = face.top + face.height * 0.62;
  final aX = lc?.x ?? face.left + face.width * 0.27;
  final aY = lc?.y ?? cheekY;
  final bX = rc?.x ?? face.left + face.width * 0.73;
  final bY = rc?.y ?? cheekY;
  final r = face.width * 0.07;
  final la = _meanLumaAround(frame, aX, aY, r);
  final lb = _meanLumaAround(frame, bX, bY, r);
  final brighter = math.max(la, lb);
  final side = brighter <= 0 ? 1.0 : (la - lb).abs() / brighter;

  double? motion;
  if (previous != null && face.width > 0) {
    final d = face.center - previous.center;
    motion = d.length / face.width;
  }

  return LiveMeasure(
    faceCount: faces.length,
    faceWidthRatio: face.width / frame.uprightWidth,
    yaw: face.yaw,
    pitch: face.pitch,
    roll: face.roll,
    smile: face.smile,
    leftEyeOpen: face.leftEyeOpen,
    rightEyeOpen: face.rightEyeOpen,
    meanLuma: meanLuma,
    clipFraction: clip,
    sideLight: side,
    motion: motion,
  );
}

double _meanLumaAround(FrameData f, double cx, double cy, double r) {
  var sum = 0.0;
  var n = 0;
  const k = 7;
  for (var j = 0; j < k; j++) {
    for (var i = 0; i < k; i++) {
      final y = f.lumaAtUpright(
        cx - r + 2 * r * (i + 0.5) / k,
        cy - r + 2 * r * (j + 0.5) / k,
      );
      if (y < 0) continue;
      sum += y;
      n++;
    }
  }
  return n == 0 ? 0 : sum / n;
}

/// 게이트 판정. 순서는 사용자에게 안내할 우선순위다.
List<GateStatus> evaluateGates(
  LiveMeasure m, [
  GateThresholds t = const GateThresholds(),
]) {
  if (m.faceCount == 0) {
    return [
      const GateStatus(Gate.face, false, '얼굴이 보이지 않아요'),
      for (final g in Gate.values.skip(1)) GateStatus(g, false, ''),
    ];
  }

  final out = <GateStatus>[];

  out.add(m.faceCount == 1
      ? const GateStatus(Gate.face, true, '얼굴 1명')
      : const GateStatus(Gate.face, false, '한 사람만 화면에 들어오게 해 주세요'));

  if (m.faceWidthRatio < t.minFaceWidthRatio) {
    out.add(const GateStatus(Gate.distance, false, '조금 더 가까이 와 주세요'));
  } else if (m.faceWidthRatio > t.maxFaceWidthRatio) {
    out.add(const GateStatus(Gate.distance, false, '조금 더 멀리 해 주세요'));
  } else {
    out.add(const GateStatus(Gate.distance, true, '거리 적당'));
  }

  final yaw = m.yaw?.abs() ?? 0;
  final pitch = m.pitch?.abs() ?? 0;
  final roll = m.roll?.abs() ?? 0;
  if (yaw > t.maxAngleDeg) {
    out.add(const GateStatus(Gate.pose, false, '고개를 돌리지 말고 정면을 봐 주세요'));
  } else if (pitch > t.maxAngleDeg) {
    out.add(const GateStatus(Gate.pose, false, '휴대폰을 눈높이로 들어 주세요'));
  } else if (roll > t.maxAngleDeg) {
    out.add(const GateStatus(Gate.pose, false, '고개를 기울이지 말아 주세요'));
  } else {
    out.add(const GateStatus(Gate.pose, true, '정면'));
  }

  final smile = m.smile ?? 0;
  final eyeMin = math.min(m.leftEyeOpen ?? 1, m.rightEyeOpen ?? 1);
  if (smile >= t.maxSmile) {
    out.add(const GateStatus(Gate.expression, false, '웃지 말고 무표정을 유지해 주세요'));
  } else if (eyeMin <= t.minEyeOpen) {
    out.add(const GateStatus(Gate.expression, false, '눈을 편하게 떠 주세요'));
  } else {
    out.add(const GateStatus(Gate.expression, true, '무표정'));
  }

  if (m.meanLuma < t.minLuma) {
    out.add(const GateStatus(Gate.exposure, false, '너무 어두워요. 밝은 곳으로 옮겨 주세요'));
  } else if (m.meanLuma > t.maxLuma || m.clipFraction >= t.maxClipFraction) {
    out.add(const GateStatus(Gate.exposure, false, '너무 밝아요. 직사광을 피해 주세요'));
  } else {
    out.add(const GateStatus(Gate.exposure, true, '노출 적당'));
  }

  out.add(m.sideLight < t.maxSideLight
      ? const GateStatus(Gate.sideLight, true, '조명 고름')
      : const GateStatus(Gate.sideLight, false, '한쪽만 밝아요. 빛을 정면으로 받아 주세요'));

  final motion = m.motion;
  out.add(motion != null && motion < t.maxMotion
      ? const GateStatus(Gate.stability, true, '안정')
      : const GateStatus(Gate.stability, false, '잠시 멈춰 주세요'));

  return out;
}
