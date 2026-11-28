import 'dart:typed_data';

import 'color.dart';
import 'geometry.dart';

enum PixelFormat { nv21, bgra8888 }

double _clampD(double v, double lo, double hi) => v < lo ? lo : (v > hi ? hi : v);

/// 카메라 프레임 한 장: 원시 바이트와, ML Kit 좌표(바로 세운 영상)를 버퍼 좌표로 바꾸는 방법.
///
/// - Android(CameraX, NV21): 버퍼는 센서 방향 그대로이고 좌우 반전이 없다.
///   ML Kit에 넘긴 회전값만큼 돌리면 바로 선 영상이 된다.
/// - iOS(BGRA): 버퍼가 이미 세로로 서 있고 전면 카메라는 좌우 반전되어 있다. (기기 검증 전)
class FrameData {
  FrameData({
    required this.bytes,
    required this.width,
    required this.height,
    required this.bytesPerRow,
    required this.format,
    required this.rotation,
    required this.mirrored,
    this.exposureTimeNs,
    this.sensitivity,
  }) : toBuffer = uprightToBuffer(rotation, width, height);

  final Uint8List bytes;

  /// 버퍼 크기 (회전 전).
  final int width;
  final int height;
  final int bytesPerRow;
  final PixelFormat format;

  /// 버퍼를 바로 세우기 위한 시계 방향 회전 각도.
  final int rotation;

  /// 바로 세운 영상이 거울상(셀카 화면처럼 좌우 반전)인지.
  final bool mirrored;

  final int? exposureTimeNs;
  final double? sensitivity;

  /// 바로 세운 좌표 → 버퍼 좌표.
  final Affine2 toBuffer;

  int get uprightWidth => rotation % 180 == 0 ? width : height;
  int get uprightHeight => rotation % 180 == 0 ? height : width;

  /// 바이트를 복사한 사본. 카메라 플러그인이 버퍼를 재사용해도 안전하게 보관할 때 쓴다.
  FrameData copyBytes() => FrameData(
        bytes: Uint8List.fromList(bytes),
        width: width,
        height: height,
        bytesPerRow: bytesPerRow,
        format: format,
        rotation: rotation,
        mirrored: mirrored,
        exposureTimeNs: exposureTimeNs,
        sensitivity: sensitivity,
      );

  /// 바이트 길이가 형식에 맞는지.
  bool get hasValidLength {
    if (width <= 0 || height <= 0) return false;
    switch (format) {
      case PixelFormat.nv21:
        if (bytesPerRow < width) return false;
        final lastUv = bytesPerRow * height +
            ((height - 1) >> 1) * bytesPerRow +
            ((width - 1) & ~1) +
            1;
        return bytes.length > lastUv;
      case PixelFormat.bgra8888:
        if (bytesPerRow < width * 4) return false;
        return bytes.length >= (height - 1) * bytesPerRow + width * 4;
    }
  }

  /// 버퍼 정수 좌표의 밝기(0~255). 범위 밖이면 -1.
  int lumaAtBuffer(int x, int y) {
    if (x < 0 || y < 0 || x >= width || y >= height) return -1;
    switch (format) {
      case PixelFormat.nv21:
        return bytes[y * bytesPerRow + x];
      case PixelFormat.bgra8888:
        final i = y * bytesPerRow + x * 4;
        return (bytes[i + 2] * 299 + bytes[i + 1] * 587 + bytes[i] * 114 + 500) ~/
            1000;
    }
  }

  /// 바로 세운 좌표의 밝기 (가장 가까운 화소). 범위 밖이면 -1.
  int lumaAtUpright(double ux, double uy) => lumaAtBuffer(
        toBuffer.applyX(ux, uy).round(),
        toBuffer.applyY(ux, uy).round(),
      );

  /// 버퍼 정수 좌표의 RGB (0xRRGGBB). 범위 밖이면 -1.
  int rgbAtBuffer(int x, int y) {
    if (x < 0 || y < 0 || x >= width || y >= height) return -1;
    switch (format) {
      case PixelFormat.nv21:
        final yy = bytes[y * bytesPerRow + x];
        final i = bytesPerRow * height + (y >> 1) * bytesPerRow + (x & ~1);
        return yuvToRgbPacked(
          yy.toDouble(),
          bytes[i + 1].toDouble(),
          bytes[i].toDouble(),
        );
      case PixelFormat.bgra8888:
        final i = y * bytesPerRow + x * 4;
        return (bytes[i + 2] << 16) | (bytes[i + 1] << 8) | bytes[i];
    }
  }

  /// 바로 세운 좌표의 RGB (가장 가까운 화소). 범위 밖이면 -1.
  int rgbAtUpright(double ux, double uy) => rgbAtBuffer(
        toBuffer.applyX(ux, uy).round(),
        toBuffer.applyY(ux, uy).round(),
      );

  /// 연속 버퍼 좌표에서 이중선형 보간한 RGB (0xRRGGBB).
  /// 화소 중심이 정수 좌표다. 버퍼 밖(가장자리에서 반 화소 초과)이면 -1.
  int sampleRgbBilinear(double bx, double by) {
    if (bx < -0.5 || by < -0.5 || bx > width - 0.5 || by > height - 0.5) {
      return -1;
    }
    return switch (format) {
      PixelFormat.nv21 => _nv21Bilinear(bx, by),
      PixelFormat.bgra8888 => _bgraBilinear(bx, by),
    };
  }

  int _nv21Bilinear(double bx, double by) {
    final w = width;
    final h = height;
    final s = bytesPerRow;
    final p = bytes;

    // 밝기(Y): 전해상도 이중선형
    final x = _clampD(bx, 0, w - 1.0);
    final y = _clampD(by, 0, h - 1.0);
    final x0 = x.floor();
    final y0 = y.floor();
    final x1 = x0 + 1 < w ? x0 + 1 : x0;
    final y1 = y0 + 1 < h ? y0 + 1 : y0;
    final fx = x - x0;
    final fy = y - y0;
    final r0 = y0 * s;
    final r1 = y1 * s;
    final yTop = p[r0 + x0] + (p[r0 + x1] - p[r0 + x0]) * fx;
    final yBot = p[r1 + x0] + (p[r1 + x1] - p[r1 + x0]) * fx;
    final yy = yTop + (yBot - yTop) * fy;

    // 색차(VU 인터리브, 2×2 서브샘플): 반해상도 격자에서 이중선형
    final cw = (w + 1) >> 1;
    final chh = (h + 1) >> 1;
    final cx = _clampD((x - 0.5) / 2, 0, cw - 1.0);
    final cy = _clampD((y - 0.5) / 2, 0, chh - 1.0);
    final cx0 = cx.floor();
    final cy0 = cy.floor();
    final cx1 = cx0 + 1 < cw ? cx0 + 1 : cx0;
    final cy1 = cy0 + 1 < chh ? cy0 + 1 : cy0;
    final gx = cx - cx0;
    final gy = cy - cy0;
    final base = s * h;
    final i00 = base + cy0 * s + cx0 * 2;
    final i01 = base + cy0 * s + cx1 * 2;
    final i10 = base + cy1 * s + cx0 * 2;
    final i11 = base + cy1 * s + cx1 * 2;
    final vTop = p[i00] + (p[i01] - p[i00]) * gx;
    final vBot = p[i10] + (p[i11] - p[i10]) * gx;
    final uTop = p[i00 + 1] + (p[i01 + 1] - p[i00 + 1]) * gx;
    final uBot = p[i10 + 1] + (p[i11 + 1] - p[i10 + 1]) * gx;
    return yuvToRgbPacked(
      yy,
      uTop + (uBot - uTop) * gy,
      vTop + (vBot - vTop) * gy,
    );
  }

  int _bgraBilinear(double bx, double by) {
    final x = _clampD(bx, 0, width - 1.0);
    final y = _clampD(by, 0, height - 1.0);
    final x0 = x.floor();
    final y0 = y.floor();
    final x1 = x0 + 1 < width ? x0 + 1 : x0;
    final y1 = y0 + 1 < height ? y0 + 1 : y0;
    final fx = x - x0;
    final fy = y - y0;
    final s = bytesPerRow;
    final p = bytes;
    final i00 = y0 * s + x0 * 4;
    final i01 = y0 * s + x1 * 4;
    final i10 = y1 * s + x0 * 4;
    final i11 = y1 * s + x1 * 4;
    var out = 0;
    // 채널 순서: B(0), G(1), R(2) → 0xRRGGBB로 모은다.
    for (var c = 0; c < 3; c++) {
      final top = p[i00 + c] + (p[i01 + c] - p[i00 + c]) * fx;
      final bot = p[i10 + c] + (p[i11 + c] - p[i10 + c]) * fx;
      final v = (top + (bot - top) * fy).round().clamp(0, 255);
      out |= v << (8 * c);
    }
    return out;
  }
}
