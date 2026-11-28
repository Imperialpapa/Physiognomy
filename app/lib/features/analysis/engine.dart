import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../../core/color.dart';
import '../../core/face_geometry.dart';
import '../../core/frame_data.dart';
import '../../core/geometry.dart';
import '../../core/stats.dart';
import 'zones.dart';

// 분석 파이프라인 (설계서 4.2~4.4절). 모두 기기 안에서, 아이솔레이트로 실행한다.
//
// 1. 두 눈 중심으로 닮음 변환을 구해 512×512 정렬 크롭을 만든다 (거울상).
// 2. ML Kit 윤곽을 크롭 좌표로 옮겨 피부/눈/눈썹/입술 마스크를 만든다.
// 3. 부위 사각형 안의 피부 화소만 CIELAB으로 바꿔 중앙값·균일도·윤기를 잰다.
// 4. 형태 지표(부기·눈 뜸·입꼬리·미간)와 조명 특성, 품질 점수를 잰다.
// 5. 연속 3장의 지표 중앙값과 프레임 간 표준편차를 낸다.

/// 분석 알고리즘 버전. 지표 정의가 바뀌면 올린다 (설계서 10.3절: 엔진 버전 관리).
/// 반복성 통계는 같은 버전끼리만 비교한다.
/// p0.2: 이마·턱 옆 부위를 얼굴 윤곽 안으로 맞춤.
///
/// 지표를 새로 더하기만 할 때는 올리지 않는다 (기존 지표의 정의가 그대로라 지난 기록과
/// 비교할 수 있다). 2026-11-28: 얼굴 양옆 배경 light.side* 추가.
const String kEngineVersion = 'p0.2';

/// 얼굴 양옆 배경을 기준으로 쓰기 위한 최소 표본 수.
const int kMinSideSamples = 24;

/// 정렬 얼굴 크롭 크기 (설계서 4.2절).
const int kCropSize = 512;

/// 크롭 안에서 두 눈 중심 사이 거리(px)와 두 눈 중점 위치.
const double kCanonEyeDist = 140;
const double kCanonCx = 256;
const double kCanonCy = 200;

/// 부위 통계를 내기 위한 최소 화소 수.
const int kMinZonePixels = 30;

/// 하이라이트(윤기) 판정: 얼굴 L* 중앙값보다 이만큼 밝은 화소.
const double kShineDeltaL = 15;

// 마스크 라벨
const int _out = 0;
const int _skin = 1;
const int _eye = 2;
const int _brow = 3;
const int _lipMargin = 4;
const int _lips = 5;
const int _mouth = 6;

class AnalysisException implements Exception {
  const AnalysisException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 촬영된 프레임과 그 프레임에서 검출한 얼굴.
class CapturedFrame {
  const CapturedFrame({
    required this.frame,
    required this.face,
    required this.timeMs,
  });

  final FrameData frame;
  final FaceGeometry face;
  final int timeMs;
}

class FrameAnalysis {
  const FrameAnalysis({
    required this.metrics,
    required this.quality,
    required this.zoneRects,
    required this.zoneCounts,
    required this.crop,
    required this.labels,
    required this.outlines,
  });

  final Map<String, double> metrics;
  final double quality;

  /// 크롭 좌표의 부위 사각형 [x1, y1, x2, y2].
  final Map<String, List<double>> zoneRects;
  final Map<String, int> zoneCounts;

  /// 크롭 RGB (kCropSize × kCropSize × 3).
  final Uint8List crop;

  /// 크롭 화소별 마스크 라벨.
  final Uint8List labels;

  /// 오버레이용 윤곽 (크롭 좌표).
  final Map<String, List<Vec2>> outlines;
}

class BurstResult {
  const BurstResult({
    required this.metrics,
    required this.spread,
    required this.quality,
    required this.frameQualities,
    required this.zoneRects,
    required this.zoneCounts,
    required this.cropJpg,
    required this.overlayJpg,
    required this.framesUsed,
    required this.warnings,
  });

  /// 지표별 프레임 중앙값.
  final Map<String, double> metrics;

  /// 지표별 프레임 간 표준편차 (측정 한 번 안의 잡음).
  final Map<String, double> spread;
  final double quality;
  final List<double> frameQualities;
  final Map<String, List<double>> zoneRects;
  final Map<String, int> zoneCounts;
  final Uint8List cropJpg;
  final Uint8List overlayJpg;
  final int framesUsed;
  final List<String> warnings;
}

/// [analyzeBurst]를 백그라운드 아이솔레이트에서 실행한다.
///
/// 최상위 함수로 둔 이유: State 메서드 안에서 만든 클로저는 State 전체(카메라 등)를
/// 함께 붙잡아 아이솔레이트로 보내려다 실패할 수 있다. 여기서는 [frames]만 넘어간다.
Future<BurstResult> analyzeBurstInBackground(List<CapturedFrame> frames) =>
    Isolate.run(() => analyzeBurst(frames));

/// 연속 촬영 묶음을 분석한다. 분석 가능한 프레임이 하나도 없으면 [AnalysisException].
BurstResult analyzeBurst(List<CapturedFrame> frames) {
  final analyses = <FrameAnalysis>[];
  final warnings = <String>[];
  for (final f in frames) {
    try {
      analyses.add(analyzeFrame(f));
    } on AnalysisException catch (e) {
      warnings.add(e.message);
    }
  }
  if (analyses.isEmpty) {
    throw AnalysisException(
        warnings.isEmpty ? '분석할 프레임이 없어요' : warnings.first);
  }

  final keys = <String>{for (final a in analyses) ...a.metrics.keys};
  final metrics = <String, double>{};
  final spread = <String, double>{};
  for (final k in keys) {
    // FrameAnalysis.metrics에는 유한한 값만 들어 있다 (put에서 거름).
    final vs = <double>[for (final a in analyses) ?a.metrics[k]];
    if (vs.isEmpty) continue;
    metrics[k] = median(vs);
    spread[k] = vs.length >= 2 ? sampleSd(vs) : 0;
  }

  final qualities = [for (final a in analyses) a.quality];
  var best = analyses.first;
  for (final a in analyses) {
    if (a.quality > best.quality) best = a;
  }

  final cropImage = img.Image.fromBytes(
    width: kCropSize,
    height: kCropSize,
    bytes: Uint8List.fromList(best.crop).buffer,
    numChannels: 3,
  );

  return BurstResult(
    metrics: metrics,
    spread: spread,
    quality: median(qualities),
    frameQualities: qualities,
    zoneRects: best.zoneRects,
    zoneCounts: best.zoneCounts,
    cropJpg: img.encodeJpg(cropImage, quality: 92),
    overlayJpg: img.encodeJpg(drawOverlay(best), quality: 85),
    framesUsed: analyses.length,
    warnings: warnings,
  );
}

/// 프레임 한 장 분석.
FrameAnalysis analyzeFrame(CapturedFrame cf) {
  final frame = cf.frame;
  final face = cf.face;
  if (!frame.hasValidLength) {
    throw const AnalysisException('프레임 데이터 길이가 형식과 맞지 않아요');
  }
  final eyeA = face.contour(Contour.leftEye);
  final eyeB = face.contour(Contour.rightEye);
  if (eyeA == null || eyeB == null || face.contour(Contour.face) == null) {
    throw const AnalysisException('얼굴 윤곽을 찾지 못했어요');
  }

  // ── 1. 정렬 변환 ────────────────────────────────────────────────
  // 크롭은 거울상으로 만든다: 피사체의 왼쪽 눈이 크롭 왼쪽(x = 186)에 온다.
  // 좌우 반전이 없는 영상(안드로이드)에서는 피사체의 왼쪽 눈이 영상 오른쪽(x가 큼)에 있다.
  final ca = centroid(eyeA);
  final cb = centroid(eyeB);
  final aIsSubjectLeft = frame.mirrored ? ca.x < cb.x : ca.x > cb.x;
  final eyeLeftU = aIsSubjectLeft ? ca : cb;
  final eyeRightU = aIsSubjectLeft ? cb : ca;

  final mid = (eyeLeftU + eyeRightU) * 0.5;
  final e = eyeRightU - eyeLeftU; // 크롭의 +x 방향
  final eLen = e.length;
  if (eLen < 8) throw const AnalysisException('눈 사이 거리가 너무 작아요');
  var down = Vec2(-e.y / eLen, e.x / eLen);
  final hint = centroidOrNull(face.contour(Contour.noseBottom)) ??
      centroidOrNull(face.contour(Contour.upperLipTop)) ??
      Vec2(face.left + face.width / 2, face.top + face.height * 0.8);
  if (down.dot(hint - mid) < 0) down = down * -1;

  final k = eLen / kCanonEyeDist; // 크롭 1px = 원본 k px
  final col0 = e * (1 / kCanonEyeDist);
  final col1 = down * k;
  final toUpright = Affine2(
    col0.x,
    col1.x,
    mid.x - col0.x * kCanonCx - col1.x * kCanonCy,
    col0.y,
    col1.y,
    mid.y - col0.y * kCanonCx - col1.y * kCanonCy,
  );
  final toCanon = toUpright.inverse();
  final toBuf = toUpright.then(frame.toBuffer);

  // ── 2. 정렬 크롭 렌더링 (이중선형 표본) ────────────────────────────
  const s = kCropSize;
  final crop = Uint8List(s * s * 3);
  final inside = Uint8List(s * s);
  for (var v = 0; v < s; v++) {
    var bx = toBuf.applyX(0, v.toDouble());
    var by = toBuf.applyY(0, v.toDouble());
    for (var u = 0; u < s; u++) {
      final rgb = frame.sampleRgbBilinear(bx, by);
      if (rgb >= 0) {
        final i = v * s + u;
        crop[i * 3] = (rgb >> 16) & 0xff;
        crop[i * 3 + 1] = (rgb >> 8) & 0xff;
        crop[i * 3 + 2] = rgb & 0xff;
        inside[i] = 1;
      }
      bx += toBuf.a;
      by += toBuf.d;
    }
  }

  // ── 3. 윤곽을 크롭 좌표로 ─────────────────────────────────────────
  final cc = <String, List<Vec2>>{
    for (final entry in face.contours.entries)
      if (entry.value.isNotEmpty)
        entry.key: [for (final p in entry.value) toCanon.apply(p)],
  };
  List<Vec2>? pts(String name) => cc[name];

  const d = kCanonEyeDist;
  final eyes = [pts(Contour.leftEye)!, pts(Contour.rightEye)!]
    ..sort((p, q) => centroid(p).x.compareTo(centroid(q).x));
  final eyeL = eyes[0];
  final eyeR = eyes[1];
  final eyeLc = centroid(eyeL);
  final eyeRc = centroid(eyeR);
  final mx = (eyeLc.x + eyeRc.x) / 2;
  final eyeLineY = (eyeLc.y + eyeRc.y) / 2;

  final faceHullRaw = convexHull(pts(Contour.face)!);
  if (faceHullRaw.length < 3) {
    throw const AnalysisException('얼굴 윤곽이 부족해요');
  }
  // 가장자리의 배경·머리카락을 피하려고 얼굴 윤곽을 살짝 안으로 줄인다.
  final faceHull = dilatePolygon(faceHullRaw, -0.04 * d);

  final browsRaw = [
    [...?pts(Contour.leftEyebrowTop), ...?pts(Contour.leftEyebrowBottom)],
    [...?pts(Contour.rightEyebrowTop), ...?pts(Contour.rightEyebrowBottom)],
  ].where((b) => b.length >= 3).toList()
    ..sort((p, q) => centroid(p).x.compareTo(centroid(q).x));
  final hasBrows = browsRaw.length == 2;
  final browL = hasBrows ? browsRaw[0] : null;
  final browR = hasBrows ? browsRaw[1] : null;

  final upperLipTop = pts(Contour.upperLipTop);
  final upperLipBottom = pts(Contour.upperLipBottom);
  final lowerLipTop = pts(Contour.lowerLipTop);
  final lowerLipBottom = pts(Contour.lowerLipBottom);
  final lipsAll = [
    ...?upperLipTop,
    ...?upperLipBottom,
    ...?lowerLipTop,
    ...?lowerLipBottom,
  ];
  final hasLips = lipsAll.length >= 6;
  final lipsOuter = hasLips ? convexHull(lipsAll) : const <Vec2>[];

  // ── 4. 마스크 ──────────────────────────────────────────────────
  final labels = Uint8List(s * s);
  _fillConvex(labels, faceHull, _skin, inside: inside);
  final eyeMasks = [
    for (final eye in eyes) dilatePolygon(convexHull(eye), 0.08 * d),
  ];
  for (final m in eyeMasks) {
    _fillConvex(labels, m, _eye, onlyOver: _skin);
  }
  final browMasks = [
    for (final b in browsRaw) dilatePolygon(convexHull(b), 0.06 * d),
  ];
  for (final m in browMasks) {
    _fillConvex(labels, m, _brow, onlyOver: _skin);
  }
  if (hasLips) {
    _fillConvex(labels, dilatePolygon(lipsOuter, 0.05 * d), _lipMargin,
        onlyOver: _skin);
    _fillConvex(labels, lipsOuter, _lips, onlyOver: _lipMargin);
    final inner = convexHull([...?upperLipBottom, ...?lowerLipTop]);
    _fillConvex(labels, inner, _mouth, onlyOver: _lips);
  }

  // ── 5. 피부·입술 화소의 Lab ──────────────────────────────────────
  final labL = Float32List(s * s);
  final labA = Float32List(s * s);
  final labB = Float32List(s * s);
  final tmp = Float64List(3);
  final skinL = <double>[];
  final skinA = <double>[];
  final skinB = <double>[];
  var clipped = 0;
  for (var i = 0; i < s * s; i++) {
    final lab = labels[i];
    if (lab != _skin && lab != _lips) continue;
    final r = crop[i * 3];
    final g = crop[i * 3 + 1];
    final b = crop[i * 3 + 2];
    rgbToLab(r, g, b, tmp);
    labL[i] = tmp[0];
    labA[i] = tmp[1];
    labB[i] = tmp[2];
    if (lab == _skin) {
      skinL.add(tmp[0]);
      skinA.add(tmp[1]);
      skinB.add(tmp[2]);
      if (r >= 250 || g >= 250 || b >= 250) clipped++;
    }
  }
  if (skinL.length < 500) {
    throw const AnalysisException('피부 영역이 너무 작아요');
  }
  final faceL = median(skinL);
  final faceA = median(skinA);
  final faceB = median(skinB);
  final clipFrac = clipped / skinL.length;

  final metrics = <String, double>{};
  void put(String key, double? v) {
    if (v != null && v.isFinite) metrics[key] = v;
  }

  put('face.L', faceL);
  put('face.a', faceA);
  put('face.b', faceB);
  put('face.unif', robustSd(skinL));

  // ── 6. 랜드마크와 부위 사각형 (크롭 좌표, 단위 d = 눈 사이 거리) ────────
  final browInnerL = browL?.reduce((p, q) => p.x > q.x ? p : q) ??
      Vec2(mx - 0.22 * d, eyeLineY - 0.42 * d);
  final browInnerR = browR?.reduce((p, q) => p.x < q.x ? p : q) ??
      Vec2(mx + 0.22 * d, eyeLineY - 0.42 * d);
  final browTopY = hasBrows
      ? math.min(_minY(browL!), _minY(browR!))
      : eyeLineY - 0.55 * d;
  final browCL = browL != null
      ? centroid(browL)
      : Vec2(eyeLc.x, eyeLineY - 0.45 * d);
  final browCR = browR != null
      ? centroid(browR)
      : Vec2(eyeRc.x, eyeLineY - 0.45 * d);

  final bridge = pts(Contour.noseBridge);
  final noseTip = bridge?.reduce((p, q) => p.y > q.y ? p : q) ??
      Vec2(mx, eyeLineY + 0.65 * d);
  final noseBottom = pts(Contour.noseBottom);

  final cornerL = hasLips
      ? lipsAll.reduce((p, q) => p.x < q.x ? p : q)
      : Vec2(mx - 0.45 * d, eyeLineY + 1.05 * d);
  final cornerR = hasLips
      ? lipsAll.reduce((p, q) => p.x > q.x ? p : q)
      : Vec2(mx + 0.45 * d, eyeLineY + 1.05 * d);
  final mouthCx = (cornerL.x + cornerR.x) / 2;
  final lipLineY = (upperLipBottom != null && lowerLipTop != null)
      ? (_closestToX(upperLipBottom, mouthCx).y +
              _closestToX(lowerLipTop, mouthCx).y) /
          2
      : (cornerL.y + cornerR.y) / 2;
  final lowerLipBottomY =
      lowerLipBottom != null ? _maxY(lowerLipBottom) : lipLineY + 0.15 * d;
  final chin = faceHullRaw.reduce((p, q) => p.y > q.y ? p : q);
  final chinGap = math.max(chin.y - lowerLipBottomY, 0.2 * d);

  final cheekPts = [
    pts(Contour.leftCheek)?.first,
    pts(Contour.rightCheek)?.first,
  ].whereType<Vec2>().toList()
    ..sort((p, q) => p.x.compareTo(q.x));
  final cheekL = cheekPts.length == 2
      ? cheekPts[0]
      : Vec2(eyeLc.x - 0.05 * d, eyeLineY + 0.7 * d);
  final cheekR = cheekPts.length == 2
      ? cheekPts[1]
      : Vec2(eyeRc.x + 0.05 * d, eyeLineY + 0.7 * d);

  final outerL = eyeL.reduce((p, q) => p.x < q.x ? p : q);
  final outerR = eyeR.reduce((p, q) => p.x > q.x ? p : q);
  final browGap = browInnerR.x - browInnerL.x;

  List<double> rect(double cx, double cy, double w, double h) =>
      [cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2];

  // 이마·턱 옆 사각형은 얼굴 윤곽(줄인 것) 안으로 맞춘다. ML Kit 윤곽의 위쪽 끝은 눈썹 바로
  // 위에서 끝나는 경우가 많아, 고정 비율로 두면 사각형 대부분이 윤곽 밖에 놓이고 경계의
  // 가장자리 화소만 측정된다. (p0.1 기기 측정: 피부로 덮인 비율 이마 6~48%, 턱 옆 17~34%)
  const inset = 0.03 * d;

  final indang = rect(
    (browInnerL.x + browInnerR.x) / 2,
    (browInnerL.y + browInnerR.y) / 2 - 0.02 * d,
    (0.6 * browGap).clamp(0.18 * d, 0.4 * d),
    0.26 * d,
  );

  /// 눈썹 위 ~ 윤곽 위쪽 끝 사이의 이마 띠 안에 둔다. 가로는 가장 좁은 윗줄의 윤곽 폭에 맞춘다.
  List<double> foreheadRect(double cx, double w, double maxH, double bottom) {
    final hullTop = convexVSpanAt(faceHull, cx)?.$1 ?? bottom - maxH;
    final top = math.max(hullTop + inset, bottom - maxH);
    final y0 = math.min(top, bottom - 0.06 * d); // 띠가 아주 얇아도 최소 높이는 둔다
    var x0 = cx - w / 2;
    var x1 = cx + w / 2;
    final span = convexSpanAt(faceHull, y0);
    if (span != null) {
      x0 = math.max(x0, span.$1 + inset);
      x1 = math.min(x1, span.$2 - inset);
    }
    return [x0, y0, math.max(x0, x1), bottom];
  }

  final browClear = browTopY - 0.06 * d; // 눈썹 마스크(0.06d 확장) 바로 위
  final chinRect = rect(
    mouthCx,
    lowerLipBottomY + 0.6 * chinGap,
    0.5 * d,
    math.max(0.12 * d, 0.45 * chinGap),
  );

  /// 입꼬리 바로 바깥 아래 (노복궁). 가장 좁은 아랫줄이 윤곽 안에 들도록 얼굴 쪽으로 민다.
  /// [side]: 크롭 왼쪽(피사체 왼쪽)이면 -1, 오른쪽이면 +1.
  List<double> jawRect(Vec2 corner, double side) {
    const w = 0.24 * d;
    const h = 0.26 * d;
    final cy = (lipLineY + chin.y) / 2 + 0.05 * d;
    final y0 = cy - h / 2;
    final y1 = cy + h / 2;
    var x0 = corner.x + side * 0.08 * d - w / 2;
    var x1 = x0 + w;
    final span = convexSpanAt(faceHull, y1) ?? convexSpanAt(faceHull, cy);
    if (span != null) {
      final lo = span.$1 + inset;
      final hi = span.$2 - inset;
      if (x0 < lo) {
        x1 += lo - x0;
        x0 = lo;
      }
      if (x1 > hi) {
        x0 -= x1 - hi;
        x1 = hi;
      }
    }
    // 턱(가운데) 사각형과 겹치지 않게
    if (side < 0) {
      x1 = math.min(x1, chinRect[0] - 0.02 * d);
    } else {
      x0 = math.max(x0, chinRect[2] + 0.02 * d);
    }
    return [x0, y0, math.max(x0, x1), y1];
  }

  final zoneRects = <String, List<double>>{
    'indang': indang,
    'forehead': foreheadRect(
        mx, 0.6 * d, 0.4 * d, math.min(browClear, indang[1] - 0.02 * d)),
    'foreheadL': foreheadRect(browCL.x, 0.42 * d, 0.26 * d, browClear),
    'foreheadR': foreheadRect(browCR.x, 0.42 * d, 0.26 * d, browClear),
    'sangeun': rect(mx, eyeLineY, 0.2 * d, 0.24 * d),
    'nose': rect(noseTip.x, noseTip.y - 0.08 * d, 0.3 * d, 0.22 * d),
    'undereyeL': rect(eyeLc.x, _maxY(eyeL) + 0.14 * d, 0.42 * d, 0.18 * d),
    'undereyeR': rect(eyeRc.x, _maxY(eyeR) + 0.14 * d, 0.42 * d, 0.18 * d),
    'cheekL': rect(cheekL.x, cheekL.y, 0.36 * d, 0.32 * d),
    'cheekR': rect(cheekR.x, cheekR.y, 0.36 * d, 0.32 * d),
    'eyetailL': rect(outerL.x - 0.17 * d, outerL.y + 0.02 * d, 0.2 * d, 0.24 * d),
    'eyetailR': rect(outerR.x + 0.17 * d, outerR.y + 0.02 * d, 0.2 * d, 0.24 * d),
    'chin': chinRect,
    'jawL': jawRect(cornerL, -1),
    'jawR': jawRect(cornerR, 1),
    'lips': hasLips ? _bbox(lipsOuter) : rect(mouthCx, lipLineY, 0.9 * d, 0.3 * d),
  };

  // ── 7. 부위 통계 ────────────────────────────────────────────────
  final zoneCounts = <String, int>{};
  var zonesOk = 0;
  for (final z in zoneDefs) {
    final r = zoneRects[z.id]!;
    final want = z.lips ? _lips : _skin;
    final zL = <double>[];
    final zA = <double>[];
    final zB = <double>[];
    final x0 = math.max(0, r[0].ceil());
    final x1 = math.min(s - 1, r[2].floor());
    final y0 = math.max(0, r[1].ceil());
    final y1 = math.min(s - 1, r[3].floor());
    for (var y = y0; y <= y1; y++) {
      for (var x = x0; x <= x1; x++) {
        final i = y * s + x;
        if (labels[i] != want) continue;
        zL.add(labL[i]);
        zA.add(labA[i]);
        zB.add(labB[i]);
      }
    }
    zoneCounts[z.id] = zL.length;
    if (zL.length < kMinZonePixels) continue;
    zonesOk++;
    final ml = median(zL);
    final ma = median(zA);
    final mb = median(zB);
    put('${z.id}.L', ml);
    put('${z.id}.a', ma);
    put('${z.id}.b', mb);
    put('${z.id}.dL', ml - faceL);
    put('${z.id}.da', ma - faceA);
    put('${z.id}.db', mb - faceB);
    put('${z.id}.unif', robustSd(zL));
    put('${z.id}.shine',
        zL.where((v) => v >= faceL + kShineDeltaL).length / zL.length);
  }

  // ── 8. 형태 지표 (단위 d) ────────────────────────────────────────
  double? widthAt(double y) {
    final sp = convexSpanAt(faceHullRaw, y);
    return sp == null ? null : (sp.$2 - sp.$1) / d;
  }

  put('shape.faceW_nose', widthAt(noseTip.y));
  put('shape.faceW_mouth', widthAt(lipLineY));
  var cheekW = 0.0;
  for (var y = eyeLineY; y <= noseTip.y; y += 2) {
    cheekW = math.max(cheekW, widthAt(y) ?? 0);
  }
  put('shape.faceW_cheek', cheekW > 0 ? cheekW : null);
  put('shape.faceLen', (chin.y - eyeLineY) / d);
  put('shape.earL', _openRatio(eyeL));
  put('shape.earR', _openRatio(eyeR));
  if (hasLips) {
    final angL = math.atan2(lipLineY - cornerL.y, (mouthCx - cornerL.x).abs());
    final angR = math.atan2(lipLineY - cornerR.y, (cornerR.x - mouthCx).abs());
    put('shape.mouthAngle', (angL + angR) / 2 * 180 / math.pi);
    put('shape.mouthW', (cornerR.x - cornerL.x) / d);
  }
  if (hasBrows) {
    put('shape.browGap', browGap / d);
    put('shape.browH',
        ((eyeLineY - browCL.y) + (eyeLineY - browCR.y)) / 2 / d);
    put('shape.browInnerH',
        ((eyeLineY - browInnerL.y) + (eyeLineY - browInnerR.y)) / 2 / d);
  }
  if (bridge != null) put('shape.noseLen', (noseTip.y - eyeLineY) / d);
  if (noseBottom != null && noseBottom.length >= 2) {
    put('shape.noseW', (_maxX(noseBottom) - _minX(noseBottom)) / d);
  }

  put('pose.yaw', face.yaw);
  put('pose.pitch', face.pitch);
  put('pose.roll', face.roll);
  put('prob.smile', face.smile);
  put('prob.eyeL', aIsSubjectLeft ? face.leftEyeOpen : face.rightEyeOpen);
  put('prob.eyeR', aIsSubjectLeft ? face.rightEyeOpen : face.leftEyeOpen);

  // ── 9. 조명 특성 (설계서 4.3절) ───────────────────────────────────
  put('light.faceL', faceL);
  put('light.clip', clipFrac);
  var lrRel = 0.0;
  final cl = metrics['cheekL.L'];
  final cr = metrics['cheekR.L'];
  if (cl != null && cr != null) {
    put('light.lr', cl - cr);
    final yl = lToY(cl);
    final yr = lToY(cr);
    lrRel = (yl - yr).abs() / math.max(math.max(yl, yr), 1e-6);
    put('light.lrRel', lrRel);
  }
  final bg = _backgroundRgb(frame, face);
  if (bg != null) {
    put('light.bgR', bg.$1);
    put('light.bgG', bg.$2);
    put('light.bgB', bg.$3);
    put('light.warmth', (bg.$1 - bg.$3) / (bg.$1 + bg.$2 + bg.$3 + 1e-6));
  }
  final side = _sideBackground(frame, face);
  if (side != null) {
    put('light.sideR', side.r);
    put('light.sideG', side.g);
    put('light.sideB', side.b);
    put('light.sideSd', side.sd);
    put('light.sideN', side.n.toDouble());
  }
  put('light.frameY', _frameMeanLuma(frame));
  if (frame.exposureTimeNs != null) {
    put('light.expoMs', frame.exposureTimeNs! / 1e6);
  }
  put('light.iso', frame.sensitivity);

  // ── 10. 품질 (0~1): 자세 × 측광 × 노출 × 부위 확보율 ───────────────
  var maxAngle = 0.0;
  for (final a in [face.yaw, face.pitch, face.roll]) {
    if (a != null) maxAngle = math.max(maxAngle, a.abs());
  }
  final poseQ = 1 - 0.3 * math.min(1.0, maxAngle / 8);
  final lightQ = 1 - 0.3 * math.min(1.0, lrRel / 0.15);
  final clipQ = 1 - 0.3 * math.min(1.0, clipFrac / 0.02);
  final levelQ = (faceL >= 35 && faceL <= 85) ? 1.0 : 0.8;
  final zoneQ = 0.7 + 0.3 * zonesOk / zoneDefs.length;
  final quality =
      (poseQ * lightQ * clipQ * levelQ * zoneQ).clamp(0.0, 1.0).toDouble();

  return FrameAnalysis(
    metrics: metrics,
    quality: quality,
    zoneRects: zoneRects,
    zoneCounts: zoneCounts,
    crop: crop,
    labels: labels,
    outlines: {
      'face': faceHull,
      for (var i = 0; i < eyeMasks.length; i++) 'eye$i': eyeMasks[i],
      for (var i = 0; i < browMasks.length; i++) 'brow$i': browMasks[i],
      if (hasLips) 'lips': lipsOuter,
    },
  );
}

/// 볼록 다각형을 중심에서 바깥으로 [margin]px 만큼 넓힌다 (음수면 줄임).
/// 꼭짓점을 중심 방향으로 옮기는 근사지만, 마스크 여유를 주기에는 충분하다.
List<Vec2> dilatePolygon(List<Vec2> poly, double margin) {
  if (poly.length < 3) return poly;
  final c = centroid(poly);
  final out = <Vec2>[];
  for (final p in poly) {
    final v = p - c;
    final len = v.length;
    out.add(len < 1e-9 ? p : c + v * (math.max(0.0, len + margin) / len));
  }
  return out;
}

/// 크롭 위 정렬 오버레이: 마스크 밖은 어둡게, 부위 사각형과 윤곽을 그린다.
img.Image drawOverlay(FrameAnalysis a) {
  const s = kCropSize;
  final rgb = Uint8List.fromList(a.crop);
  for (var i = 0; i < s * s; i++) {
    final lab = a.labels[i];
    if (lab == _skin || lab == _lips) continue;
    final f = lab == _out ? 0.35 : 0.6;
    rgb[i * 3] = (rgb[i * 3] * f).round();
    rgb[i * 3 + 1] = (rgb[i * 3 + 1] * f).round();
    rgb[i * 3 + 2] = (rgb[i * 3 + 2] * f).round();
  }
  final im = img.Image.fromBytes(
    width: s,
    height: s,
    bytes: rgb.buffer,
    numChannels: 3,
  );
  final outline = img.ColorRgb8(230, 230, 230);
  for (final poly in a.outlines.values) {
    for (var i = 0; i < poly.length; i++) {
      final p = poly[i];
      final q = poly[(i + 1) % poly.length];
      img.drawLine(
        im,
        x1: p.x.round(),
        y1: p.y.round(),
        x2: q.x.round(),
        y2: q.y.round(),
        color: outline,
      );
    }
  }
  for (final z in zoneDefs) {
    final r = a.zoneRects[z.id];
    if (r == null) continue;
    final ok = (a.zoneCounts[z.id] ?? 0) >= kMinZonePixels;
    final c = ok
        ? img.ColorRgb8((z.color >> 16) & 0xff, (z.color >> 8) & 0xff, z.color & 0xff)
        : img.ColorRgb8(255, 0, 0);
    img.drawRect(
      im,
      x1: r[0].round(),
      y1: r[1].round(),
      x2: r[2].round(),
      y2: r[3].round(),
      color: c,
      thickness: 2,
    );
  }
  return im;
}

void _fillConvex(
  Uint8List labels,
  List<Vec2> hull,
  int label, {
  Uint8List? inside,
  int? onlyOver,
}) {
  if (hull.length < 3) return;
  const s = kCropSize;
  final y0 = math.max(0, _minY(hull).ceil());
  final y1 = math.min(s - 1, _maxY(hull).floor());
  for (var y = y0; y <= y1; y++) {
    final span = convexSpanAt(hull, y.toDouble());
    if (span == null) continue;
    final x0 = math.max(0, span.$1.ceil());
    final x1 = math.min(s - 1, span.$2.floor());
    for (var x = x0; x <= x1; x++) {
      final i = y * s + x;
      if (inside != null && inside[i] == 0) continue;
      if (onlyOver != null && labels[i] != onlyOver) continue;
      labels[i] = label;
    }
  }
}

double _minX(List<Vec2> p) => p.map((v) => v.x).reduce(math.min);
double _maxX(List<Vec2> p) => p.map((v) => v.x).reduce(math.max);
double _minY(List<Vec2> p) => p.map((v) => v.y).reduce(math.min);
double _maxY(List<Vec2> p) => p.map((v) => v.y).reduce(math.max);

List<double> _bbox(List<Vec2> p) => [_minX(p), _minY(p), _maxX(p), _maxY(p)];

Vec2 _closestToX(List<Vec2> p, double x) =>
    p.reduce((a, b) => (a.x - x).abs() <= (b.x - x).abs() ? a : b);

/// 눈 뜬 정도: 크롭 좌표(눈 선이 수평)에서 눈 윤곽의 높이 / 폭.
double? _openRatio(List<Vec2> eye) {
  final w = _maxX(eye) - _minX(eye);
  if (w <= 0) return null;
  return (_maxY(eye) - _minY(eye)) / w;
}

/// 배경의 평균 RGB (회색 가정 조명 추정). 얼굴 상자를 15% 넓힌 영역은 뺀다.
(double, double, double)? _backgroundRgb(FrameData f, FaceGeometry face) {
  final mx = face.width * 0.15;
  final my = face.height * 0.15;
  final l = face.left - mx;
  final t = face.top - my;
  final r = face.left + face.width + mx;
  final b = face.top + face.height + my;
  var sr = 0.0, sg = 0.0, sb = 0.0;
  var n = 0;
  const grid = 32;
  final w = f.uprightWidth;
  final h = f.uprightHeight;
  for (var j = 0; j < grid; j++) {
    final y = (j + 0.5) * h / grid;
    for (var i = 0; i < grid; i++) {
      final x = (i + 0.5) * w / grid;
      if (x >= l && x <= r && y >= t && y <= b) continue;
      final rgb = f.rgbAtUpright(x, y);
      if (rgb < 0) continue;
      sr += packedR(rgb);
      sg += packedG(rgb);
      sb += packedB(rgb);
      n++;
    }
  }
  if (n < 20) return null;
  return (sr / n, sg / n, sb / n);
}

/// 얼굴 양옆 배경: 노출 보정의 기준 (exposure.dart).
///
/// 화면 위 끝에서 턱 높이까지, 얼굴 상자를 좌우로 15% 넓힌 바깥만 본다. 턱 아래의 옷과 어깨는
/// 날마다 바뀌어 기준이 될 수 없으므로 뺀다. 날아간 화소와 아주 어두운 화소도 뺀다.
/// 머리카락이나 물건이 조금 섞여도 흔들리지 않게 채널별 중앙값을 쓰고, 배경이 얼마나
/// 고른지 알 수 있게 밝기 산포([sd], 0~255 단위)와 표본 수([n])를 함께 낸다.
({double r, double g, double b, double sd, int n})? _sideBackground(
    FrameData f, FaceGeometry face) {
  final margin = face.width * 0.15;
  final left = face.left - margin;
  final right = face.left + face.width + margin;
  final bottom = face.top + face.height;
  const grid = 48;
  final w = f.uprightWidth;
  final h = f.uprightHeight;
  final rs = <double>[];
  final gs = <double>[];
  final bs = <double>[];
  final ys = <double>[];
  for (var j = 0; j < grid; j++) {
    final y = (j + 0.5) * h / grid;
    if (y > bottom) break;
    for (var i = 0; i < grid; i++) {
      final x = (i + 0.5) * w / grid;
      if (x >= left && x <= right) continue;
      final rgb = f.rgbAtUpright(x, y);
      if (rgb < 0) continue;
      final r = packedR(rgb);
      final g = packedG(rgb);
      final b = packedB(rgb);
      if (r >= 250 || g >= 250 || b >= 250) continue;
      final luma = 0.299 * r + 0.587 * g + 0.114 * b;
      if (luma < 16) continue;
      rs.add(r.toDouble());
      gs.add(g.toDouble());
      bs.add(b.toDouble());
      ys.add(luma);
    }
  }
  if (rs.length < kMinSideSamples) return null;
  return (
    r: median(rs),
    g: median(gs),
    b: median(bs),
    sd: robustSd(ys),
    n: rs.length,
  );
}

double _frameMeanLuma(FrameData f) {
  var sum = 0.0;
  var n = 0;
  const grid = 32;
  for (var j = 0; j < grid; j++) {
    final y = ((j + 0.5) * f.height / grid).floor();
    for (var i = 0; i < grid; i++) {
      final x = ((i + 0.5) * f.width / grid).floor();
      final v = f.lumaAtBuffer(x, y);
      if (v < 0) continue;
      sum += v;
      n++;
    }
  }
  return n == 0 ? 0 : sum / n;
}
