import 'dart:math' as math;

// 통계 도구. 설계서 5.1절: 산포는 1.4826 × MAD (이상치에 강함).

/// 중앙값. 빈 목록이면 NaN. 입력은 바꾸지 않는다.
double median(Iterable<double> xs) {
  final s = xs.toList()..sort();
  final n = s.length;
  if (n == 0) return double.nan;
  return n.isOdd ? s[n ~/ 2] : (s[n ~/ 2 - 1] + s[n ~/ 2]) / 2;
}

/// 분위수 (선형 보간, R type 7). [q]는 0~1.
double quantile(Iterable<double> xs, double q) {
  final s = xs.toList()..sort();
  final n = s.length;
  if (n == 0) return double.nan;
  if (n == 1) return s.first;
  final h = (n - 1) * q.clamp(0.0, 1.0);
  final lo = h.floor();
  final hi = math.min(lo + 1, n - 1);
  return s[lo] + (h - lo) * (s[hi] - s[lo]);
}

double mean(Iterable<double> xs) {
  var sum = 0.0;
  var n = 0;
  for (final x in xs) {
    sum += x;
    n++;
  }
  return n == 0 ? double.nan : sum / n;
}

/// 표본 표준편차 (n−1). 2개 미만이면 NaN.
double sampleSd(Iterable<double> xs) {
  final list = xs.toList();
  final n = list.length;
  if (n < 2) return double.nan;
  final m = mean(list);
  var ss = 0.0;
  for (final x in list) {
    ss += (x - m) * (x - m);
  }
  return math.sqrt(ss / (n - 1));
}

/// 중앙값 절대 편차 (보정 계수 없음).
double mad(Iterable<double> xs) {
  final list = xs.toList();
  if (list.isEmpty) return double.nan;
  final m = median(list);
  return median(list.map((x) => (x - m).abs()));
}

/// 강건 표준편차 = 1.4826 × MAD. 정규분포에서 표준편차와 일치한다.
double robustSd(Iterable<double> xs) => 1.4826 * mad(xs);

/// 스피어만 순위 상관 (동점은 평균 순위). 쌍이 3개 미만이거나 한쪽이 모두 같으면 NaN.
double spearman(List<double> xs, List<double> ys) {
  final n = math.min(xs.length, ys.length);
  if (n < 3) return double.nan;
  final rx = _ranks(xs.sublist(0, n));
  final ry = _ranks(ys.sublist(0, n));
  final mx = mean(rx);
  final my = mean(ry);
  var sxy = 0.0;
  var sxx = 0.0;
  var syy = 0.0;
  for (var i = 0; i < n; i++) {
    final dx = rx[i] - mx;
    final dy = ry[i] - my;
    sxy += dx * dy;
    sxx += dx * dx;
    syy += dy * dy;
  }
  if (sxx <= 0 || syy <= 0) return double.nan;
  return sxy / math.sqrt(sxx * syy);
}

List<double> _ranks(List<double> v) {
  final order = List<int>.generate(v.length, (i) => i)
    ..sort((a, b) => v[a].compareTo(v[b]));
  final ranks = List<double>.filled(v.length, 0);
  var i = 0;
  while (i < order.length) {
    var j = i;
    while (j + 1 < order.length && v[order[j + 1]] == v[order[i]]) {
      j++;
    }
    final avg = (i + j) / 2 + 1;
    for (var k = i; k <= j; k++) {
      ranks[order[k]] = avg;
    }
    i = j + 1;
  }
  return ranks;
}

/// 집단 내 합동 표준편차와 자유도.
/// 각 집단의 평균 편차 제곱합을 모아 Σ(n_i − 1)로 나눈다. 2개 미만 집단은 건너뛴다.
({double sd, int df}) pooledWithinSd(Iterable<List<double>> groups) {
  var ss = 0.0;
  var df = 0;
  for (final g in groups) {
    if (g.length < 2) continue;
    final m = mean(g);
    for (final x in g) {
      ss += (x - m) * (x - m);
    }
    df += g.length - 1;
  }
  return (sd: df == 0 ? double.nan : math.sqrt(ss / df), df: df);
}
