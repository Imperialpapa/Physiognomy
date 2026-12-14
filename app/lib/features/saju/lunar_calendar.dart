import 'data/lunar_table.dart';

// 한국 음력 ↔ 양력 (1899~2049년).
//
// 날짜는 시간대와 상관없는 "달력의 날"로만 다룬다 (UTC 자정의 날 번호).

class LunarDate {
  const LunarDate(this.year, this.month, this.day, {this.leap = false});

  final int year;
  final int month;
  final int day;

  /// 윤달인지.
  final bool leap;

  @override
  bool operator ==(Object other) =>
      other is LunarDate &&
      other.year == year &&
      other.month == month &&
      other.day == day &&
      other.leap == leap;

  @override
  int get hashCode => Object.hash(year, month, day, leap);

  @override
  String toString() => '$year-${leap ? '윤' : ''}$month-$day';
}

int _dayNumber(int y, int m, int d) =>
    DateTime.utc(y, m, d).millisecondsSinceEpoch ~/ 86400000;

class _LunarYear {
  _LunarYear(this.year) : _packed = kLunarYears[year - kLunarFirstYear];

  final int year;
  final int _packed;

  /// 윤달 (없으면 0).
  int get leapMonth => (_packed >> 6) & 15;
  int get monthCount => leapMonth == 0 ? 12 : 13;

  /// 설날(음력 1월 1일)의 날 번호.
  int get firstDay => _dayNumber(year, 1, 1) + (_packed & 63);

  /// [i]번째 달(0부터, 윤달 포함 순서)의 날 수.
  int lengthAt(int i) => ((_packed >> (10 + i)) & 1) == 1 ? 30 : 29;

  /// [i]번째 달의 (월, 윤달 여부).
  (int, bool) monthAt(int i) {
    final leap = leapMonth;
    if (leap == 0 || i < leap) return (i + 1, false);
    return i == leap ? (leap, true) : (i, false);
  }

  /// (월, 윤달 여부)가 몇 번째 달인지. 없는 달이면 null.
  int? indexOf(int month, bool leap) {
    if (month < 1 || month > 12) return null;
    final lm = leapMonth;
    if (leap) return lm == month ? month : null;
    return lm != 0 && month > lm ? month : month - 1;
  }
}

bool _inTable(int lunarYear) =>
    lunarYear >= kLunarFirstYear && lunarYear <= kLunarLastYear;

/// 양력 날짜의 음력. 표 밖이면 null.
LunarDate? solarToLunar(int year, int month, int day) {
  final n = _dayNumber(year, month, day);
  var ly = year;
  if (!_inTable(ly) && !_inTable(ly - 1)) return null;
  if (!_inTable(ly) || n < _LunarYear(ly).firstDay) ly--;
  if (!_inTable(ly)) return null;
  final y = _LunarYear(ly);
  var rest = n - y.firstDay;
  if (rest < 0) return null;
  for (var i = 0; i < y.monthCount; i++) {
    final len = y.lengthAt(i);
    if (rest < len) {
      final (m, leap) = y.monthAt(i);
      return LunarDate(ly, m, rest + 1, leap: leap);
    }
    rest -= len;
  }
  return null;
}

/// 음력 날짜의 양력 (UTC 자정). 없는 날짜거나 표 밖이면 null.
DateTime? lunarToSolar(int year, int month, int day, {bool leap = false}) {
  if (!_inTable(year)) return null;
  final y = _LunarYear(year);
  final index = y.indexOf(month, leap);
  if (index == null || day < 1 || day > y.lengthAt(index)) return null;
  var n = y.firstDay + day - 1;
  for (var i = 0; i < index; i++) {
    n += y.lengthAt(i);
  }
  return DateTime.fromMillisecondsSinceEpoch(n * 86400000, isUtc: true);
}

/// 음력 [year]년의 윤달 (없으면 0, 표 밖이면 0).
int lunarLeapMonth(int year) => _inTable(year) ? _LunarYear(year).leapMonth : 0;

/// 음력 [year]년 [month]월의 날 수 (29 또는 30). 없는 달이면 null.
int? lunarMonthDays(int year, int month, {bool leap = false}) {
  if (!_inTable(year)) return null;
  final y = _LunarYear(year);
  final index = y.indexOf(month, leap);
  return index == null ? null : y.lengthAt(index);
}
