// 하루 시간대(슬롯)와 운세일. 설계서 3.1절.
//
// 슬롯은 기상 시각 W 기준:
//   아침 W−1h ~ W+4h, 점심 W+4h ~ W+9h, 저녁 W+9h ~ 다음 아침 슬롯 전.
// 운세일(day key)은 아침 슬롯이 시작될 때 바뀐다. (W=07:00이면 새벽 1시 측정은 전날 저녁)

enum Slot {
  morning('아침'),
  midday('점심'),
  evening('저녁');

  const Slot(this.label);
  final String label;

  static Slot fromName(String name) =>
      Slot.values.firstWhere((s) => s.name == name, orElse: () => Slot.morning);
}

class SlotClock {
  const SlotClock({this.wakeMinutes = 7 * 60});

  /// 기상 시각 (자정부터 분).
  final int wakeMinutes;

  /// 운세일이 시작되는 시각 (= 아침 슬롯 시작, W − 1h).
  int get dayStartMinutes => (wakeMinutes - 60) % 1440;

  int _minutesSinceDayStart(DateTime local) {
    final tod = local.hour * 60 + local.minute;
    return (tod - dayStartMinutes) % 1440;
  }

  Slot slotOf(DateTime local) {
    final m = _minutesSinceDayStart(local);
    if (m < 5 * 60) return Slot.morning;
    if (m < 10 * 60) return Slot.midday;
    return Slot.evening;
  }

  /// 'yyyy-MM-dd' 형식의 운세일 = 이 측정이 속한 하루 구간의 기상 시각이 있는 날짜.
  /// (기상 00:30처럼 아침 슬롯이 전날 밤에 시작해도 날짜가 자연스럽게 붙는다)
  String dayKeyOf(DateTime local) {
    final sinceStart = _minutesSinceDayStart(local);
    final wake = local
        .subtract(Duration(minutes: sinceStart))
        .add(const Duration(minutes: 60));
    return formatDate(wake);
  }

  static String formatDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

  static String formatHm(int minutes) =>
      '${_two((minutes ~/ 60) % 24)}:${_two(minutes % 60)}';
}

String _two(int v) => v.toString().padLeft(2, '0');

const _sijin = ['자', '축', '인', '묘', '진', '사', '오', '미', '신', '유', '술', '해'];

/// 시진 표기. 예: 07:30 → "진시(07~09시)". 자시는 23~01시.
String sijinLabel(DateTime local) {
  final idx = ((local.hour + 1) % 24) ~/ 2;
  final start = (idx * 2 + 23) % 24;
  final end = (start + 2) % 24;
  return '${_sijin[idx]}시(${_two(start)}~${_two(end)}시)';
}
