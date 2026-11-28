import 'dart:math' as math;
import 'dart:typed_data';

// 색 변환: sRGB(8비트) → 선형 RGB → XYZ(D65) → CIELAB.
// 설계서 4.3절. 모든 판정은 본인 기준선 대비 변화로만 하므로 절대 피부색은 쓰지 않는다.

final Float64List _srgbToLinearLut = Float64List.fromList([
  for (var i = 0; i < 256; i++) _srgbToLinear(i / 255),
]);

double _srgbToLinear(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double srgb8ToLinear(int v) => _srgbToLinearLut[v];

// D65 기준 백색
const double _xn = 0.95047;
const double _yn = 1.0;
const double _zn = 1.08883;
const double _eps = 216 / 24389; // (6/29)^3
const double _kappa = 24389 / 27;

double _labF(double t) =>
    t > _eps ? math.pow(t, 1 / 3).toDouble() : (_kappa * t + 16) / 116;

/// 8비트 sRGB → CIELAB(D65). [out]의 [offset]부터 L*, a*, b*를 쓴다.
void rgbToLab(int r, int g, int b, List<double> out, [int offset = 0]) {
  final rl = _srgbToLinearLut[r];
  final gl = _srgbToLinearLut[g];
  final bl = _srgbToLinearLut[b];
  final x = (0.4124564 * rl + 0.3575761 * gl + 0.1804375 * bl) / _xn;
  final y = (0.2126729 * rl + 0.7151522 * gl + 0.0721750 * bl) / _yn;
  final z = (0.0193339 * rl + 0.1191920 * gl + 0.9503041 * bl) / _zn;
  final fx = _labF(x);
  final fy = _labF(y);
  final fz = _labF(z);
  out[offset] = 116 * fy - 16;
  out[offset + 1] = 500 * (fx - fy);
  out[offset + 2] = 200 * (fy - fz);
}

/// sRGB(0~255, 소수 허용) → CIELAB(D65). 여러 화소의 평균·중앙값처럼 정수가 아닌 값에 쓴다.
(double, double, double) srgbToLab(double r, double g, double b) {
  double lin(double v) => _srgbToLinear(v.clamp(0, 255) / 255);
  final rl = lin(r);
  final gl = lin(g);
  final bl = lin(b);
  final fx = _labF((0.4124564 * rl + 0.3575761 * gl + 0.1804375 * bl) / _xn);
  final fy = _labF((0.2126729 * rl + 0.7151522 * gl + 0.0721750 * bl) / _yn);
  final fz = _labF((0.0193339 * rl + 0.1191920 * gl + 0.9503041 * bl) / _zn);
  return (116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz));
}

/// L* → 상대 휘도 Y (0~1).
double lToY(double l) {
  final fy = (l + 16) / 116;
  return fy > 6 / 29 ? fy * fy * fy : (116 * fy - 16) / _kappa;
}

int _clamp255(double v) => v <= 0 ? 0 : (v >= 255 ? 255 : v.round());

/// JFIF(전범위 BT.601) YUV → 0xRRGGBB. 안드로이드 카메라 YUV는 JFIF 범위를 쓴다.
int yuvToRgbPacked(double y, double u, double v) {
  final du = u - 128;
  final dv = v - 128;
  final r = _clamp255(y + 1.402 * dv);
  final g = _clamp255(y - 0.344136 * du - 0.714136 * dv);
  final b = _clamp255(y + 1.772 * du);
  return (r << 16) | (g << 8) | b;
}

/// 8비트 RGB → JFIF YUV. 테스트와 합성 영상 생성용.
(double, double, double) rgbToYuv(int r, int g, int b) => (
      0.299 * r + 0.587 * g + 0.114 * b,
      -0.168736 * r - 0.331264 * g + 0.5 * b + 128,
      0.5 * r - 0.418688 * g - 0.081312 * b + 128,
    );

int packedR(int rgb) => (rgb >> 16) & 0xff;
int packedG(int rgb) => (rgb >> 8) & 0xff;
int packedB(int rgb) => rgb & 0xff;
