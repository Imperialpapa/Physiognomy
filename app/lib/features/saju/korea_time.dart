// 한국 법정시의 변천 (표준시 변경과 서머타임).
//
// 태어난 시각은 그때의 시계로 적혀 있다. 절기와 견주려면 절대 시각(UTC)이 필요하고,
// 시주를 세우려면 서머타임을 걷어 낸 시각이 필요하다.
// 표는 tzdata 의 Asia/Seoul 과 같다 (tool/gen_saju_tables.py --transitions 로 확인).

class KoreaTime {
  const KoreaTime(this.offsetMinutes, this.dstMinutes);

  /// 그때 시계가 UTC 보다 몇 분 앞섰는지 (서머타임 포함).
  final int offsetMinutes;

  /// 그 가운데 서머타임으로 당겨진 분.
  final int dstMinutes;

  /// 서머타임을 뺀 표준시의 UTC 차이.
  int get standardMinutes => offsetMinutes - dstMinutes;
}

/// 동경 127.5도 기준 지역시의 UTC 차이 (분). 한국의 옛 표준시이기도 하다.
const kLocalMeanOffsetMinutes = 510;

class _Segment {
  _Segment(List<int> at, this.offset, this.dst)
    : fromUtc = at.isEmpty
          ? null
          : DateTime.utc(at[0], at[1], at[2], at[3], at[4]);

  /// 이 구간이 시작되는 시각 (UTC). 맨 앞 구간은 null.
  final DateTime? fromUtc;
  final int offset;
  final int dst;
}

final _segments = <_Segment>[
  _Segment([], 508, 0), // 서울 지방평균시 (+8:27:52)
  _Segment([1908, 3, 31, 15, 32], 510, 0), // 표준시 동경 127.5도
  _Segment([1911, 12, 31, 15, 30], 540, 0), // 동경 135도
  _Segment([1948, 5, 31, 15, 0], 600, 60),
  _Segment([1948, 9, 12, 14, 0], 540, 0),
  _Segment([1949, 4, 2, 15, 0], 600, 60),
  _Segment([1949, 9, 10, 14, 0], 540, 0),
  _Segment([1950, 3, 31, 15, 0], 600, 60),
  _Segment([1950, 9, 9, 14, 0], 540, 0),
  _Segment([1951, 5, 5, 15, 0], 600, 60),
  _Segment([1951, 9, 8, 14, 0], 540, 0),
  _Segment([1954, 3, 20, 15, 0], 510, 0), // 다시 동경 127.5도
  _Segment([1955, 5, 4, 15, 30], 570, 60),
  _Segment([1955, 9, 8, 14, 30], 510, 0),
  _Segment([1956, 5, 19, 15, 30], 570, 60),
  _Segment([1956, 9, 29, 14, 30], 510, 0),
  _Segment([1957, 5, 4, 15, 30], 570, 60),
  _Segment([1957, 9, 21, 14, 30], 510, 0),
  _Segment([1958, 5, 3, 15, 30], 570, 60),
  _Segment([1958, 9, 20, 14, 30], 510, 0),
  _Segment([1959, 5, 2, 15, 30], 570, 60),
  _Segment([1959, 9, 19, 14, 30], 510, 0),
  _Segment([1960, 4, 30, 15, 30], 570, 60),
  _Segment([1960, 9, 17, 14, 30], 510, 0),
  _Segment([1961, 8, 9, 15, 30], 540, 0), // 다시 동경 135도
  _Segment([1987, 5, 9, 17, 0], 600, 60),
  _Segment([1987, 10, 10, 17, 0], 540, 0),
  _Segment([1988, 5, 7, 17, 0], 600, 60),
  _Segment([1988, 10, 8, 17, 0], 540, 0),
];

/// 한국의 시계가 [wall]을 가리킬 때의 법정시.
///
/// [wall]은 시계에 보이는 년월일시분을 그대로 담은 값이다 (`DateTime.utc(…)`로 만든다).
/// 서머타임이 끝나 같은 시각이 두 번 오는 한 시간은 앞의 것(서머타임)으로 본다.
KoreaTime koreaTimeAt(DateTime wall) {
  _Segment? fallback;
  for (var i = 0; i < _segments.length; i++) {
    final s = _segments[i];
    final utc = wall.subtract(Duration(minutes: s.offset));
    final from = s.fromUtc;
    final until = i + 1 < _segments.length ? _segments[i + 1].fromUtc : null;
    final afterStart = from == null || !utc.isBefore(from);
    if (afterStart && (until == null || utc.isBefore(until))) {
      return KoreaTime(s.offset, s.dst);
    }
    // 서머타임이 시작되며 건너뛴 시각: 바로 뒤 구간으로 본다
    if (afterStart) fallback = s;
  }
  final s = fallback ?? _segments.last;
  return KoreaTime(s.offset, s.dst);
}
