import 'geometry.dart';

/// ML Kit 윤곽 이름 (FaceContourType.name과 같다).
abstract final class Contour {
  static const face = 'face';
  static const leftEyebrowTop = 'leftEyebrowTop';
  static const leftEyebrowBottom = 'leftEyebrowBottom';
  static const rightEyebrowTop = 'rightEyebrowTop';
  static const rightEyebrowBottom = 'rightEyebrowBottom';
  static const leftEye = 'leftEye';
  static const rightEye = 'rightEye';
  static const upperLipTop = 'upperLipTop';
  static const upperLipBottom = 'upperLipBottom';
  static const lowerLipTop = 'lowerLipTop';
  static const lowerLipBottom = 'lowerLipBottom';
  static const noseBridge = 'noseBridge';
  static const noseBottom = 'noseBottom';
  static const leftCheek = 'leftCheek';
  static const rightCheek = 'rightCheek';
}

/// 검출된 얼굴 한 개 (플러그인 타입과 분리한 순수 데이터, 아이솔레이트로 보낼 수 있음).
/// 좌표는 모두 ML Kit 기준인 "바로 세운 영상" 좌표다.
class FaceGeometry {
  const FaceGeometry({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    this.yaw,
    this.pitch,
    this.roll,
    this.smile,
    this.leftEyeOpen,
    this.rightEyeOpen,
    this.contours = const {},
  });

  final double left;
  final double top;
  final double width;
  final double height;

  /// headEulerAngleY (좌우 회전), X (상하), Z (기울기). 단위: 도.
  final double? yaw;
  final double? pitch;
  final double? roll;

  final double? smile;
  final double? leftEyeOpen;
  final double? rightEyeOpen;

  final Map<String, List<Vec2>> contours;

  Vec2 get center => Vec2(left + width / 2, top + height / 2);

  List<Vec2>? contour(String name) {
    final c = contours[name];
    return (c == null || c.isEmpty) ? null : c;
  }

  bool get hasCoreContours =>
      contour(Contour.face) != null &&
      contour(Contour.leftEye) != null &&
      contour(Contour.rightEye) != null;
}
