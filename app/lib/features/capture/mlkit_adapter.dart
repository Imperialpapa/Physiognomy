import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import '../../core/face_geometry.dart';
import '../../core/geometry.dart';

/// ML Kit [Face] → 플러그인과 분리된 [FaceGeometry].
FaceGeometry faceGeometryFromMlKit(Face f) {
  final contours = <String, List<Vec2>>{};
  for (final entry in f.contours.entries) {
    final c = entry.value;
    if (c == null || c.points.isEmpty) continue;
    contours[entry.key.name] = [
      for (final p in c.points) Vec2(p.x.toDouble(), p.y.toDouble()),
    ];
  }
  final b = f.boundingBox;
  return FaceGeometry(
    left: b.left,
    top: b.top,
    width: b.width,
    height: b.height,
    yaw: f.headEulerAngleY,
    pitch: f.headEulerAngleX,
    roll: f.headEulerAngleZ,
    smile: f.smilingProbability,
    leftEyeOpen: f.leftEyeOpenProbability,
    rightEyeOpen: f.rightEyeOpenProbability,
    contours: contours,
  );
}
