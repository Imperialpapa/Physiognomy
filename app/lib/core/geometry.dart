import 'dart:math' as math;

/// 2차원 점/벡터 (불변).
class Vec2 {
  const Vec2(this.x, this.y);

  final double x;
  final double y;

  Vec2 operator +(Vec2 o) => Vec2(x + o.x, y + o.y);
  Vec2 operator -(Vec2 o) => Vec2(x - o.x, y - o.y);
  Vec2 operator *(double k) => Vec2(x * k, y * k);

  double dot(Vec2 o) => x * o.x + y * o.y;
  double get length => math.sqrt(x * x + y * y);

  List<double> toJson() => [x, y];

  static Vec2 fromJson(List<dynamic> j) =>
      Vec2((j[0] as num).toDouble(), (j[1] as num).toDouble());

  @override
  String toString() => '(${x.toStringAsFixed(1)}, ${y.toStringAsFixed(1)})';
}

/// 점들의 산술 평균. 빈 목록이면 null.
Vec2? centroidOrNull(List<Vec2>? pts) {
  if (pts == null || pts.isEmpty) return null;
  var sx = 0.0, sy = 0.0;
  for (final p in pts) {
    sx += p.x;
    sy += p.y;
  }
  return Vec2(sx / pts.length, sy / pts.length);
}

Vec2 centroid(List<Vec2> pts) {
  final c = centroidOrNull(pts);
  if (c == null) throw ArgumentError('empty point list');
  return c;
}

/// 볼록 껍질 (Andrew monotone chain). 점의 순서와 무관하게 동작한다.
/// 꼭짓점 순서대로 반환하며, 서로 다른 점이 3개 미만이면 그 점들을 그대로 반환한다.
List<Vec2> convexHull(Iterable<Vec2> points) {
  final pts = points.toList()
    ..sort((a, b) => a.x != b.x ? a.x.compareTo(b.x) : a.y.compareTo(b.y));
  final uniq = <Vec2>[];
  for (final p in pts) {
    if (uniq.isEmpty || uniq.last.x != p.x || uniq.last.y != p.y) uniq.add(p);
  }
  if (uniq.length < 3) return uniq;

  double cross(Vec2 o, Vec2 a, Vec2 b) =>
      (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);

  final lower = <Vec2>[];
  for (final p in uniq) {
    while (lower.length >= 2 &&
        cross(lower[lower.length - 2], lower.last, p) <= 0) {
      lower.removeLast();
    }
    lower.add(p);
  }
  final upper = <Vec2>[];
  for (final p in uniq.reversed) {
    while (upper.length >= 2 &&
        cross(upper[upper.length - 2], upper.last, p) <= 0) {
      upper.removeLast();
    }
    upper.add(p);
  }
  lower.removeLast();
  upper.removeLast();
  return [...lower, ...upper];
}

/// 볼록 다각형 안에 있는지 (경계 포함). 꼭짓점 방향(시계/반시계)과 무관.
bool insideConvex(List<Vec2> hull, double x, double y) {
  if (hull.length < 3) return false;
  bool? positive;
  for (var i = 0; i < hull.length; i++) {
    final a = hull[i];
    final b = hull[(i + 1) % hull.length];
    final c = (b.x - a.x) * (y - a.y) - (b.y - a.y) * (x - a.x);
    if (c == 0) continue;
    final s = c > 0;
    positive ??= s;
    if (s != positive) return false;
  }
  return true;
}

/// 높이 y에서 볼록 다각형의 가로 구간 [왼쪽, 오른쪽]. 만나지 않으면 null.
(double, double)? convexSpanAt(List<Vec2> hull, double y) {
  final n = hull.length;
  if (n < 3) return null;
  var lo = double.infinity;
  var hi = double.negativeInfinity;
  for (var i = 0; i < n; i++) {
    final a = hull[i];
    final b = hull[(i + 1) % n];
    final crosses = (a.y <= y && b.y >= y) || (b.y <= y && a.y >= y);
    if (!crosses) continue;
    if (a.y == b.y) {
      lo = math.min(lo, math.min(a.x, b.x));
      hi = math.max(hi, math.max(a.x, b.x));
    } else {
      final x = a.x + (y - a.y) / (b.y - a.y) * (b.x - a.x);
      lo = math.min(lo, x);
      hi = math.max(hi, x);
    }
  }
  if (lo > hi) return null;
  return (lo, hi);
}

/// 세로선 x에서 볼록 다각형의 세로 구간 [위, 아래]. 만나지 않으면 null.
(double, double)? convexVSpanAt(List<Vec2> hull, double x) =>
    convexSpanAt([for (final p in hull) Vec2(p.y, p.x)], x);

/// 다각형을 꼭짓점 평균 중심으로 k배 확대/축소.
List<Vec2> scalePolygon(List<Vec2> poly, double k) {
  if (poly.isEmpty) return poly;
  final c = centroid(poly);
  return [for (final p in poly) c + (p - c) * k];
}

/// 아핀 변환 (x, y) → (a·x + b·y + c, d·x + e·y + f).
class Affine2 {
  const Affine2(this.a, this.b, this.c, this.d, this.e, this.f);

  final double a, b, c, d, e, f;

  static const identity = Affine2(1, 0, 0, 0, 1, 0);

  Vec2 apply(Vec2 p) => Vec2(a * p.x + b * p.y + c, d * p.x + e * p.y + f);
  double applyX(double x, double y) => a * x + b * y + c;
  double applyY(double x, double y) => d * x + e * y + f;

  /// p ↦ next(this(p)) 합성.
  Affine2 then(Affine2 n) => Affine2(
        n.a * a + n.b * d,
        n.a * b + n.b * e,
        n.a * c + n.b * f + n.c,
        n.d * a + n.e * d,
        n.d * b + n.e * e,
        n.d * c + n.e * f + n.f,
      );

  double get det => a * e - b * d;

  /// 길이 배율 (닮음 변환일 때 정확, 일반 아핀이면 면적 기준 평균 배율).
  double get scale => math.sqrt(det.abs());

  Affine2 inverse() {
    final dt = det;
    if (dt == 0) throw StateError('singular affine transform');
    final ia = e / dt, ib = -b / dt, id = -d / dt, ie = a / dt;
    return Affine2(ia, ib, -(ia * c + ib * f), id, ie, -(id * c + ie * f));
  }
}

/// ML Kit 좌표(바로 세운 영상) → 카메라 버퍼 좌표.
///
/// [rotation]은 버퍼를 바로 세우기 위해 시계 방향으로 돌려야 하는 각도(0/90/180/270)다.
/// 버퍼 크기는 회전 전 기준([bufferWidth] × [bufferHeight]).
Affine2 uprightToBuffer(int rotation, int bufferWidth, int bufferHeight) {
  final w = bufferWidth.toDouble();
  final h = bufferHeight.toDouble();
  switch (rotation) {
    case 0:
      return Affine2.identity;
    case 90:
      return Affine2(0, 1, 0, -1, 0, h - 1);
    case 180:
      return Affine2(-1, 0, w - 1, 0, -1, h - 1);
    case 270:
      return Affine2(0, -1, w - 1, 1, 0, 0);
    default:
      throw ArgumentError.value(rotation, 'rotation', 'must be 0/90/180/270');
  }
}
