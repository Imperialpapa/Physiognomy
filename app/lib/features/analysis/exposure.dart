import '../../core/color.dart';

// 노출 보정 (설계서 4.3절).
//
// 카메라는 켤 때마다 자동 노출을 조금씩 다르게 잡는다. 그래서 같은 얼굴을 같은 자리에서
// 찍어도 사진 전체가 밝거나 어둡게 기록된다. 노출은 얼굴과 배경의 빛 양에 똑같은 배수로
// 걸리므로, 배경 밝기를 늘 같은 값으로 맞추면 지울 수 있다.
//
// 빛 양이 k배가 되면 CIELAB의 (L*+16), a*, b*는 모두 k^(1/3)배가 된다. 밝기만이 아니라
// 붉은기·노란기 수치도 함께 커진다는 뜻이다. 그래서 세 값에 같은 배수 s를 곱한다:
//
//   s  = (기준 배경 L* + 16) ÷ (배경 L* + 16)
//   L' = (L* + 16)·s − 16,   a' = a*·s,   b' = b*·s
//
// 2026-11-02 실측(5회 연속 측정)의 측정 간 표준편차:
//   L* 1.00 → 0.52,  a* 0.25 → 0.05,  b* 0.30 → 0.24
// 같은 자료에서 견줘 본 다른 방식: 배경의 a*·b*를 빼기(a* 0.10, b* 0.22), 곱한 뒤 빼기
// (a* 0.14, b* 0.31), 채널별로 나누기(a* 0.21, b* 0.27). 배경 색을 빼는 화이트밸런스
// 보정은 이 자료에서는 이득이 없어 넣지 않았다. 5회뿐인 자료라, 기록이 쌓이면 다시 견준다.
//
// 값은 저장하지 않고 측정에 저장된 재료에서 매번 계산한다. 계산식을 바꾸면
// [kExposureNormVersion]을 올린다: 지난 기록에도 새 식이 그대로 적용된다.
//
// 한계: 카메라의 노출 차이만 지운다. 자리를 옮기거나(배경이 바뀜), 얼굴에만 닿는 빛이
// 달라지거나, 조명 색이 바뀌면 보정되지 않는다. "같은 자리, 같은 조명"은 여전히 필요하다.

/// 노출 보정 계산식의 버전.
const String kExposureNormVersion = 'n1';

/// 보정 후 배경이 갖게 되는 밝기 (L*). 값의 크기를 맞추는 기준일 뿐이다.
const double kRefBackgroundL = 60;

/// 배경을 기준으로 쓸 수 있는 밝기 범위 (L*). 너무 어둡거나 날아간 배경은 쓰지 않는다.
const double kMinBackgroundL = 20;
const double kMaxBackgroundL = 95;

/// 노출 보정한 얼굴 전체 색의 지표 이름.
const String kFaceLn = 'face.Ln';
const String kFaceAn = 'face.an';
const String kFaceBn = 'face.bn';

/// 배경 RGB(0~255)가 기준 밝기가 되도록 맞추는 배수. 배경을 기준으로 쓸 수 없으면 null.
double? exposureScale(double bgR, double bgG, double bgB) {
  final (bgL, _, _) = srgbToLab(bgR, bgG, bgB);
  if (!bgL.isFinite || bgL < kMinBackgroundL || bgL > kMaxBackgroundL) {
    return null;
  }
  return (kRefBackgroundL + 16) / (bgL + 16);
}

/// 얼굴 색 (L*, a*, b*)을 배경 RGB에 견줘 보정한다. 배경을 기준으로 쓸 수 없으면 null.
(double, double, double)? normalizeFaceColor({
  required double faceL,
  required double faceA,
  required double faceB,
  required double bgR,
  required double bgG,
  required double bgB,
}) {
  final s = exposureScale(bgR, bgG, bgB);
  if (s == null) return null;
  return ((faceL + 16) * s - 16, faceA * s, faceB * s);
}

/// 측정 지표에서 노출 보정한 얼굴 전체 색을 계산한다: [kFaceLn], [kFaceAn], [kFaceBn].
///
/// 기준은 얼굴 양옆 배경(light.side*)만 쓴다. 턱 아래까지 포함한 배경 전체(light.bg*)는
/// 옷이 날마다 바뀌어 기준이 되지 못한다. 재료가 없으면 빈 맵.
Map<String, double> normalizedFace(Map<String, double> metrics) {
  final l = metrics['face.L'];
  final a = metrics['face.a'];
  final b = metrics['face.b'];
  final r = metrics['light.sideR'];
  final g = metrics['light.sideG'];
  final bb = metrics['light.sideB'];
  if (l == null || a == null || b == null) return const {};
  if (r == null || g == null || bb == null) return const {};
  final n = normalizeFaceColor(
      faceL: l, faceA: a, faceB: b, bgR: r, bgG: g, bgB: bb);
  if (n == null) return const {};
  return {kFaceLn: n.$1, kFaceAn: n.$2, kFaceBn: n.$3};
}

/// 저장된 지표에 계산 지표를 더한 맵 (반복성 통계·내보내기용).
Map<String, double> withDerivedMetrics(Map<String, double> metrics) {
  final derived = normalizedFace(metrics);
  return derived.isEmpty ? metrics : {...metrics, ...derived};
}
