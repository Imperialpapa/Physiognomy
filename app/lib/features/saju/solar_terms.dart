import 'dart:math' as math;

import 'data/solar_terms_table.dart';

// 12절(節): 사주의 해와 달이 바뀌는 때.
//
// 달력의 달마다 절이 하나씩 든다 (1월 소한, 2월 입춘, … 12월 대설).
// 시각은 미리 계산해 둔 표(1899~2101년)에서 읽고, 표 밖의 해는 간이 천문식으로 구한다.
// 표는 두 가지 독립된 계산이 1분 안에서 일치하는 값이고, 간이식은 최대 15분쯤 어긋난다.

/// 달력 순서의 절 이름 (1월부터).
const jeolNames = [
  '소한', '입춘', '경칩', '청명', '입하', '망종', //
  '소서', '입추', '백로', '한로', '입동', '대설',
];

/// 달력 순서의 절이 드는 태양 황경(도).
const _jeolLongitudes = [
  285.0, 315.0, 345.0, 15.0, 45.0, 75.0, //
  105.0, 135.0, 165.0, 195.0, 225.0, 255.0,
];

class Jeol {
  const Jeol(this.year, this.month, this.utc);

  /// 이 절이 드는 달력의 해와 달.
  final int year;
  final int month;

  /// 절입 시각 (UTC).
  final DateTime utc;

  String get name => jeolNames[month - 1];

  /// 이 절부터 시작하는 달의 지지 번호 (子 = 0). 입춘(2월)이 寅월이다.
  int get monthBranch => month % 12;

  /// 이 절이 속한 사주의 해. 입춘 전(1월의 소한)은 앞의 해다.
  int get sajuYear => month >= 2 ? year : year - 1;
}

/// [year]년 [month]월에 드는 절.
Jeol jeolOf(int year, int month) {
  if (year >= kJeolFirstYear && year <= kJeolLastYear) {
    final minutes = kJeolMinutes[(year - kJeolFirstYear) * 12 + month - 1];
    return Jeol(
      year,
      month,
      DateTime.fromMillisecondsSinceEpoch(minutes * 60000, isUtc: true),
    );
  }
  return Jeol(year, month, estimateJeolUtc(year, month));
}

Jeol _shift(int year, int month, int by) {
  final m = year * 12 + month - 1 + by;
  return jeolOf(m ~/ 12, m % 12 + 1);
}

/// [utc]와 같거나 그보다 앞선 마지막 절.
Jeol jeolAtOrBefore(DateTime utc) {
  final t = utc.toUtc();
  final here = jeolOf(t.year, t.month);
  return here.utc.isAfter(t) ? _shift(t.year, t.month, -1) : here;
}

/// [utc]보다 뒤에 오는 첫 절.
Jeol jeolAfter(DateTime utc) {
  final t = utc.toUtc();
  final here = jeolOf(t.year, t.month);
  return here.utc.isAfter(t) ? here : _shift(t.year, t.month, 1);
}

// ── 간이 천문식 (표 밖의 해, 그리고 표의 검산용) ────────────────────

double _rad(double deg) => deg * math.pi / 180;

/// 지구시(TT)와 세계시(UT)의 차이 ΔT (초). Espenak·Meeus 의 다항식.
double deltaTSeconds(double year) {
  // 1900년 전은 값이 작고(수 초) 쓰는 곳이 없어 1900년 값으로 둔다
  if (year < 1900) return -2.79;
  if (year < 1920) {
    final t = year - 1900;
    return -2.79 +
        1.494119 * t -
        0.0598939 * t * t +
        0.0061966 * t * t * t -
        0.000197 * t * t * t * t;
  }
  if (year < 1941) {
    final t = year - 1920;
    return 21.20 + 0.84493 * t - 0.076100 * t * t + 0.0020936 * t * t * t;
  }
  if (year < 1961) {
    final t = year - 1950;
    return 29.07 + 0.407 * t - t * t / 233 + t * t * t / 2547;
  }
  if (year < 1986) {
    final t = year - 1975;
    return 45.45 + 1.067 * t - t * t / 260 - t * t * t / 718;
  }
  if (year < 2005) {
    final t = year - 2000;
    return 63.86 +
        0.3345 * t -
        0.060374 * t * t +
        0.0017275 * t * t * t +
        0.000651814 * t * t * t * t +
        0.00002373599 * t * t * t * t * t;
  }
  if (year < 2050) {
    final t = year - 2000;
    return 62.92 + 0.32217 * t + 0.005589 * t * t;
  }
  final u = (year - 1820) / 100;
  return -20 + 32 * u * u - 0.5628 * (2150 - year);
}

/// 태양의 겉보기 황경(도). Meeus 『Astronomical Algorithms』 25장의 간이식 (오차 0.01도).
double sunApparentLongitude(DateTime utc) {
  final t0 = utc.toUtc();
  final jd = t0.millisecondsSinceEpoch / 86400000 + 2440587.5;
  final year = t0.year + (t0.month - 0.5) / 12;
  final jde = jd + deltaTSeconds(year) / 86400;
  final t = (jde - 2451545.0) / 36525;
  final l0 = 280.46646 + 36000.76983 * t + 0.0003032 * t * t;
  final m = _rad(357.52911 + 35999.05029 * t - 0.0001537 * t * t);
  final c =
      (1.914602 - 0.004817 * t - 0.000014 * t * t) * math.sin(m) +
      (0.019993 - 0.000101 * t) * math.sin(2 * m) +
      0.000289 * math.sin(3 * m);
  final omega = _rad(125.04 - 1934.136 * t);
  final lon = l0 + c - 0.00569 - 0.00478 * math.sin(omega);
  return lon % 360;
}

/// 간이식으로 구한 절입 시각 (UTC).
DateTime estimateJeolUtc(int year, int month) {
  final target = _jeolLongitudes[month - 1];
  var ms = DateTime.utc(year, month, 6).millisecondsSinceEpoch.toDouble();
  for (var i = 0; i < 6; i++) {
    final lon = sunApparentLongitude(
      DateTime.fromMillisecondsSinceEpoch(ms.round(), isUtc: true),
    );
    final diff = (target - lon + 180) % 360 - 180;
    ms += diff / 0.98565 * 86400000; // 태양은 하루에 약 0.98565도 움직인다
  }
  return DateTime.fromMillisecondsSinceEpoch(ms.round(), isUtc: true);
}
