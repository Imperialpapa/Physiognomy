import 'dart:math' as math;
import 'dart:typed_data';

import 'package:gisaek/core/color.dart';
import 'package:gisaek/core/face_geometry.dart';
import 'package:gisaek/core/frame_data.dart';
import 'package:gisaek/core/geometry.dart';

// 테스트용 합성 얼굴. 바로 세운(ML Kit 기준) 720×1280 영상에 단색 도형으로 얼굴을 그리고,
// 실제 안드로이드 카메라처럼 회전된 NV21 버퍼로 인코딩한다.
//
// 좌표는 좌우 반전이 없는 영상 기준이다: 피사체의 왼쪽 눈이 영상 오른쪽(x = 440)에 있다.

const int kUprightW = 720;
const int kUprightH = 1280;

int rgb(int r, int g, int b) => (r << 16) | (g << 8) | b;

const background = 0x808080;
final skin = rgb(200, 160, 140);
final darkSkin = rgb(160, 128, 112); // 피부 × 0.8
final eyeColor = rgb(70, 50, 50);
final browColor = rgb(60, 45, 40);
final lipColor = rgb(190, 90, 100);
final mouthColor = rgb(60, 30, 30);
final highlight = rgb(240, 220, 210);

class SyntheticFace {
  SyntheticFace(this.pixels, this.geometry);

  /// 바로 세운 영상 (0xRRGGBB, kUprightW × kUprightH).
  final Int32List pixels;
  final FaceGeometry geometry;

  int at(int x, int y) => pixels[y * kUprightW + x];
}

// ── 기준 도형 (기울기 0, 좌우 반전 없음) ─────────────────────────────

const _faceC = Vec2(360, 600);
const _faceA = 190.0; // 가로 반지름
const _faceB = 280.0; // 세로 반지름
const _eyeSubjectLeft = Vec2(440, 560);
const _eyeSubjectRight = Vec2(280, 560);
const _eyeA = 32.0;
const _eyeB = 12.0;

double _browTop(double t) => 494 - 8 * math.sin(math.pi * t);
const _browThick = 12.0;

double _lipT(double x) => (x - 290) / 140;
double _upperLipTopY(double t) => 730 - 16 * math.sin(math.pi * t);
double _upperLipBottomY(double t) => 730 - 2 * math.sin(math.pi * t);
double _lowerLipTopY(double t) => 730 + 2 * math.sin(math.pi * t);
double _lowerLipBottomY(double t) => 730 + 20 * math.sin(math.pi * t);

bool _inEllipse(double x, double y, Vec2 c, double a, double b) {
  final dx = (x - c.x) / a;
  final dy = (y - c.y) / b;
  return dx * dx + dy * dy <= 1;
}

/// 피사체의 왼쪽 눈썹은 x 395(안쪽)~500(바깥), 오른쪽 눈썹은 x축 대칭.
bool _inBrow(double x, double y) {
  for (final mirror in [false, true]) {
    final xx = mirror ? 720 - x : x;
    if (xx < 395 || xx > 500) continue;
    final t = (xx - 395) / 105;
    final top = _browTop(t);
    if (y >= top && y <= top + _browThick) return true;
  }
  return false;
}

int _paint(double x, double y, {required bool darkUnderLeftEye}) {
  if (!_inEllipse(x, y, _faceC, _faceA, _faceB)) return background;
  if (_inEllipse(x, y, _eyeSubjectLeft, _eyeA, _eyeB) ||
      _inEllipse(x, y, _eyeSubjectRight, _eyeA, _eyeB)) {
    return eyeColor;
  }
  if (_inBrow(x, y)) return browColor;
  if (x >= 290 && x <= 430) {
    final t = _lipT(x);
    if (y >= _upperLipTopY(t) && y <= _lowerLipBottomY(t)) {
      if (y > _upperLipBottomY(t) && y < _lowerLipTopY(t)) return mouthColor;
      return lipColor;
    }
  }
  final dn = (x - 360) * (x - 360) + (y - 650) * (y - 650);
  if (dn <= 100) return highlight; // 준두 하이라이트 (반지름 10)
  // 피사체 왼쪽 누당(영상 오른쪽)만 어둡게
  if (darkUnderLeftEye && x >= 400 && x <= 480 && y >= 575 && y <= 610) {
    return darkSkin;
  }
  return skin;
}

Map<String, List<Vec2>> _contours({double? faceContourTopY}) {
  List<Vec2> ellipse(Vec2 c, double a, double b, int n) => [
        for (var i = 0; i < n; i++)
          Vec2(c.x + a * math.cos(2 * math.pi * i / n),
              c.y + b * math.sin(2 * math.pi * i / n)),
      ];
  List<Vec2> brow({required bool subjectLeft, required bool top}) => [
        for (var i = 0; i < 5; i++)
          () {
            final t = i / 4;
            final x = 395 + 105 * t;
            final y = _browTop(t) + (top ? 0 : _browThick);
            return Vec2(subjectLeft ? x : 720 - x, y);
          }(),
      ];
  List<Vec2> lip(int n, double Function(double) yOf) => [
        for (var i = 0; i < n; i++)
          Vec2(290 + 140 * i / (n - 1), yOf(i / (n - 1))),
      ];
  final faceOval = ellipse(_faceC, _faceA, _faceB, 36);
  return {
    // 실제 ML Kit 윤곽은 위쪽 끝이 눈썹 바로 위에서 끝나기도 한다: 그보다 위의 점을 눌러 흉내 낸다.
    Contour.face: faceContourTopY == null
        ? faceOval
        : [for (final p in faceOval) Vec2(p.x, math.max(p.y, faceContourTopY))],
    // ML Kit 이름은 피사체 기준으로 둔다 (엔진은 이름 대신 위치로 좌우를 정한다).
    Contour.leftEye: ellipse(_eyeSubjectLeft, _eyeA, _eyeB, 16),
    Contour.rightEye: ellipse(_eyeSubjectRight, _eyeA, _eyeB, 16),
    Contour.leftEyebrowTop: brow(subjectLeft: true, top: true),
    Contour.leftEyebrowBottom: brow(subjectLeft: true, top: false),
    Contour.rightEyebrowTop: brow(subjectLeft: false, top: true),
    Contour.rightEyebrowBottom: brow(subjectLeft: false, top: false),
    Contour.noseBridge: const [Vec2(360, 560), Vec2(360, 664)],
    Contour.noseBottom: const [Vec2(330, 676), Vec2(360, 686), Vec2(390, 676)],
    Contour.upperLipTop: lip(11, _upperLipTopY),
    Contour.upperLipBottom: lip(9, _upperLipBottomY),
    Contour.lowerLipTop: lip(9, _lowerLipTopY),
    Contour.lowerLipBottom: lip(9, _lowerLipBottomY),
    Contour.leftCheek: const [Vec2(470, 650)],
    Contour.rightCheek: const [Vec2(250, 650)],
  };
}

/// 합성 얼굴을 만든다.
///
/// [rollDeg]: 얼굴 중심 기준 기울기 (영상 좌표에서 시계 방향 +).
/// [mirrored]: 셀카 화면처럼 좌우를 뒤집은 영상으로 만든다.
/// [faceContourTopY]: 얼굴 윤곽의 위쪽 끝 (기준 좌표 y). 영상의 이마는 그대로 두고 윤곽만 낮춘다.
SyntheticFace buildSyntheticFace({
  double rollDeg = 0,
  bool mirrored = false,
  bool darkUnderLeftEye = true,
  double? faceContourTopY,
}) {
  final th = rollDeg * math.pi / 180;
  final cos = math.cos(th);
  final sin = math.sin(th);
  // 기준 좌표 p → 영상 좌표: 얼굴 중심 기준 회전 후, 필요하면 좌우 반전
  Vec2 forward(Vec2 p) {
    final dx = p.x - _faceC.x;
    final dy = p.y - _faceC.y;
    final x = _faceC.x + dx * cos - dy * sin;
    final y = _faceC.y + dx * sin + dy * cos;
    return Vec2(mirrored ? kUprightW - 1 - x : x, y);
  }

  // 영상 좌표 → 기준 좌표 (역변환)
  Vec2 inverse(double x, double y) {
    final xr = mirrored ? kUprightW - 1 - x : x;
    final dx = xr - _faceC.x;
    final dy = y - _faceC.y;
    return Vec2(_faceC.x + dx * cos + dy * sin, _faceC.y - dx * sin + dy * cos);
  }

  final px = Int32List(kUprightW * kUprightH);
  for (var y = 0; y < kUprightH; y++) {
    for (var x = 0; x < kUprightW; x++) {
      final p = inverse(x.toDouble(), y.toDouble());
      px[y * kUprightW + x] =
          _paint(p.x, p.y, darkUnderLeftEye: darkUnderLeftEye);
    }
  }

  final contours = {
    for (final e in _contours(faceContourTopY: faceContourTopY).entries)
      e.key: [for (final p in e.value) forward(p)],
  };
  final faceCorners = [
    forward(Vec2(_faceC.x - _faceA, _faceC.y - _faceB)),
    forward(Vec2(_faceC.x + _faceA, _faceC.y + _faceB)),
  ];
  final left = math.min(faceCorners[0].x, faceCorners[1].x);
  final top = math.min(faceCorners[0].y, faceCorners[1].y);
  return SyntheticFace(
    px,
    FaceGeometry(
      left: left,
      top: top,
      width: 2 * _faceA,
      height: 2 * _faceB,
      yaw: 0.5,
      pitch: -1.0,
      roll: rollDeg,
      smile: 0.05,
      leftEyeOpen: 0.95,
      rightEyeOpen: 0.9,
      contours: contours,
    ),
  );
}

/// 바로 세운 영상을, [rotation]만큼 시계 방향으로 돌려야 바로 서는 NV21 버퍼로 인코딩한다.
FrameData encodeNv21(
  Int32List upright, {
  int width = kUprightW,
  int height = kUprightH,
  required int rotation,
  bool mirrored = false,
}) {
  final bw = rotation % 180 == 0 ? width : height;
  final bh = rotation % 180 == 0 ? height : width;
  final toUp = uprightToBuffer(rotation, bw, bh).inverse();
  final bytes = Uint8List(bw * bh * 3 ~/ 2);
  final us = Float64List(bw * bh);
  final vs = Float64List(bw * bh);
  for (var by = 0; by < bh; by++) {
    for (var bx = 0; bx < bw; bx++) {
      final ux = toUp.applyX(bx.toDouble(), by.toDouble()).round();
      final uy = toUp.applyY(bx.toDouble(), by.toDouble()).round();
      final c = upright[uy * width + ux];
      final (y, u, v) = rgbToYuv(packedR(c), packedG(c), packedB(c));
      bytes[by * bw + bx] = y.round().clamp(0, 255);
      us[by * bw + bx] = u;
      vs[by * bw + bx] = v;
    }
  }
  final base = bw * bh;
  for (var cy = 0; cy < bh ~/ 2; cy++) {
    for (var cx = 0; cx < bw ~/ 2; cx++) {
      var su = 0.0;
      var sv = 0.0;
      for (var dy = 0; dy < 2; dy++) {
        for (var dx = 0; dx < 2; dx++) {
          final i = (2 * cy + dy) * bw + 2 * cx + dx;
          su += us[i];
          sv += vs[i];
        }
      }
      final i = base + cy * bw + cx * 2;
      bytes[i] = (sv / 4).round().clamp(0, 255);
      bytes[i + 1] = (su / 4).round().clamp(0, 255);
    }
  }
  return FrameData(
    bytes: bytes,
    width: bw,
    height: bh,
    bytesPerRow: bw,
    format: PixelFormat.nv21,
    rotation: rotation,
    mirrored: mirrored,
  );
}

/// 기대값 계산용: 8비트 RGB의 Lab.
List<double> labOf(int c) {
  final out = List<double>.filled(3, 0);
  rgbToLab(packedR(c), packedG(c), packedB(c), out);
  return out;
}
