import 'ganji.dart';
import 'korea_time.dart';
import 'lunar_calendar.dart';
import 'solar_terms.dart';

// 사주(四柱) 계산.
//
// 순서: 입력(양력·음력, 한국의 시계 시각) → 절대 시각과 보정한 지역시 → 네 기둥 →
//       오행·십성·12운성·합충·신살 → 대운 → 세운·월운·일진.
//
// 유파에 따라 갈리는 곳은 이렇게 정했다 (화면의 "계산 근거"에도 적는다).
// - 해는 입춘에, 달은 12절에 바뀐다. 절입 시각은 분 단위로 견준다.
// - 시각은 기본으로 동경 127.5도 지역시로 고쳐 본다 (지금의 표준시보다 30분 늦다).
//   서머타임은 늘 걷어 낸다. 끄면 시계 시각을 그대로 쓴다.
// - 날은 자시(23시)에 바뀐다. 야자시를 따로 보면 23시대 출생의 일주는 그날 것을 쓴다.
// - 신강·신약과 보완 오행은 자리별 가중치로 잡는 간이 억부법이다 (정설이 하나가 아니다).

/// 풀이 규칙의 버전. 규칙의 뜻이나 숫자를 바꾸면 올린다.
const kSajuRuleVersion = 's0.2';

enum Gender {
  female('여성'),
  male('남성');

  const Gender(this.label);
  final String label;

  static Gender? fromName(Object? name) {
    for (final g in values) {
      if (g.name == name) return g;
    }
    return null;
  }
}

/// 사용자가 넣은 생년월일시.
class SajuProfile {
  const SajuProfile({
    required this.year,
    required this.month,
    required this.day,
    this.lunar = false,
    this.leapMonth = false,
    this.minuteOfDay,
    this.gender,
    this.localMeanTime = true,
    this.lateZiSameDay = false,
    this.createdAt,
  });

  /// 입력한 달력([lunar]) 기준의 년월일.
  final int year;
  final int month;
  final int day;

  /// 음력으로 넣었는지, 그 달이 윤달인지.
  final bool lunar;
  final bool leapMonth;

  /// 태어난 시각 (자정부터 분, 그때의 한국 시계). 모르면 null.
  final int? minuteOfDay;

  /// 대운의 방향을 정하는 데만 쓴다. 없으면 대운을 내지 않는다.
  final Gender? gender;

  /// 동경 127.5도 지역시로 고쳐 볼지.
  final bool localMeanTime;

  /// 야자시: 23시대 출생의 일주를 그날 것으로 볼지.
  final bool lateZiSameDay;

  /// 처음 저장한 때. 사주 풀이를 보기 시작한 날을 알려 준다
  /// (하루 평가 라벨에 일진 풀이가 끼친 영향을 나중에 가려 보기 위한 기록).
  final DateTime? createdAt;

  /// 양력 생일 (UTC 자정). 없는 날짜면 null.
  DateTime? get solarDate {
    if (lunar) return lunarToSolar(year, month, day, leap: leapMonth);
    if (year < 1 || month < 1 || month > 12 || day < 1) return null;
    final d = DateTime.utc(year, month, day);
    return d.month == month && d.day == day ? d : null;
  }

  SajuProfile copyWith({DateTime? createdAt}) => SajuProfile(
    year: year,
    month: month,
    day: day,
    lunar: lunar,
    leapMonth: leapMonth,
    minuteOfDay: minuteOfDay,
    gender: gender,
    localMeanTime: localMeanTime,
    lateZiSameDay: lateZiSameDay,
    createdAt: createdAt ?? this.createdAt,
  );

  Map<String, Object?> toJson() => {
    'v': 1,
    'year': year,
    'month': month,
    'day': day,
    'lunar': lunar,
    'leapMonth': leapMonth,
    if (minuteOfDay != null) 'minuteOfDay': minuteOfDay,
    if (gender != null) 'gender': gender!.name,
    'localMeanTime': localMeanTime,
    'lateZiSameDay': lateZiSameDay,
    if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
  };

  /// 저장된 값을 읽는다. 형식이 맞지 않으면 null.
  static SajuProfile? fromJson(Object? json) {
    if (json is! Map) return null;
    final y = json['year'], m = json['month'], d = json['day'];
    if (y is! int || m is! int || d is! int) return null;
    final minute = json['minuteOfDay'];
    final created = json['createdAt'];
    return SajuProfile(
      year: y,
      month: m,
      day: d,
      lunar: json['lunar'] == true,
      leapMonth: json['leapMonth'] == true,
      minuteOfDay: minute is int && minute >= 0 && minute < 1440
          ? minute
          : null,
      gender: Gender.fromName(json['gender']),
      localMeanTime: json['localMeanTime'] != false,
      lateZiSameDay: json['lateZiSameDay'] == true,
      createdAt: created is String ? DateTime.tryParse(created) : null,
    );
  }
}

/// 기둥의 자리.
enum PillarPos {
  hour('시주', '時柱', '시'),
  day('일주', '日柱', '일'),
  month('월주', '月柱', '월'),
  year('년주', '年柱', '년');

  const PillarPos(this.label, this.hanja, this.short);
  final String label;
  final String hanja;
  final String short;
}

/// 네 기둥. 태어난 시각을 모르면 [hour]가 없다.
class Pillars {
  const Pillars({
    required this.year,
    required this.month,
    required this.day,
    this.hour,
  });

  final Ganji year;
  final Ganji month;
  final Ganji day;
  final Ganji? hour;

  Ganji? at(PillarPos pos) => switch (pos) {
    PillarPos.year => year,
    PillarPos.month => month,
    PillarPos.day => day,
    PillarPos.hour => hour,
  };

  /// 있는 기둥의 자리 (시 · 일 · 월 · 년 순).
  List<PillarPos> get positions => [
    for (final p in PillarPos.values)
      if (at(p) != null) p,
  ];
}

/// 달력의 날 번호 (1970-01-01 = 0). 시간대와 무관하다.
int dayNumberOf(int year, int month, int day) =>
    DateTime.utc(year, month, day).millisecondsSinceEpoch ~/ 86400000;

/// 날 번호의 일진. 2000-01-01 이 戊午일이다.
Ganji dayGanji(int dayNumber) => Ganji.fromIndex(dayNumber + 17);

/// 네 기둥을 세운다. 시간대와 보정은 부르는 쪽이 정한다.
///
/// [utc]는 절기와 견줄 절대 시각, [local]은 일주·시주를 정할 그곳의 날짜와 시각이다
/// ([local]은 년월일시분만 읽는다).
Pillars pillarsAt({
  required DateTime utc,
  required DateTime local,
  bool hourKnown = true,
  bool lateZiSameDay = false,
}) {
  final jeol = jeolAtOrBefore(utc);
  final year = Ganji.fromIndex(jeol.sajuYear - 4); // 서기 4년이 甲子년
  // 寅월의 천간: 甲己년 丙, 乙庚년 戊, 丙辛년 庚, 丁壬년 壬, 戊癸년 甲
  final firstStem = (year.stem.index % 5 * 2 + 2) % 10;
  final monthStem = (firstStem + (jeol.monthBranch - 2) % 12) % 10;
  final month = Ganji(Stem.values[monthStem], Branch.values[jeol.monthBranch]);

  final today = dayNumberOf(local.year, local.month, local.day);
  final late = hourKnown && local.hour == 23; // 자시의 앞 절반
  final day = dayGanji(late && !lateZiSameDay ? today + 1 : today);
  Ganji? hour;
  if (hourKnown) {
    final branch = ((local.hour + 1) ~/ 2) % 12;
    // 시의 천간은 그 자시가 여는 날의 일간에서 나온다: 甲己일 甲子시, 乙庚일 丙子시, …
    final base = dayGanji(late ? today + 1 : today).stem.index;
    hour = Ganji(
      Stem.values[(base % 5 * 2 + branch) % 10],
      Branch.values[branch],
    );
  }
  return Pillars(year: year, month: month, day: day, hour: hour);
}

// ── 풀이의 재료 ───────────────────────────────────────────────────

/// 일간의 힘 (간이 판정).
enum Strength {
  weak('신약', '身弱'),
  balanced('중화', '中和'),
  strong('신강', '身强');

  const Strength(this.label, this.hanja);
  final String label;
  final String hanja;
}

enum RelationKind {
  stemCombine('천간합', '天干合'),
  stemClash('천간충', '天干沖'),
  branchCombine('육합', '六合'),
  branchClash('충', '沖'),
  trine('삼합', '三合');

  const RelationKind(this.label, this.hanja);
  final String label;
  final String hanja;
}

/// 기둥 사이의 합·충.
class Relation {
  const Relation(this.kind, this.at, this.chars, {this.element});

  final RelationKind kind;
  final List<PillarPos> at;

  /// 관계를 이루는 글자 (한자).
  final String chars;

  /// 합이 이루는 오행.
  final Ohaeng? element;
}

enum StarKind {
  cheoneul('천을귀인', '天乙貴人'),
  munchang('문창귀인', '文昌貴人'),
  dohwa('도화', '桃花'),
  yeokma('역마', '驛馬'),
  hwagae('화개', '華蓋');

  const StarKind(this.label, this.hanja);
  final String label;
  final String hanja;
}

/// 신살과 그것이 놓인 기둥.
class Star {
  const Star(this.kind, this.at);
  final StarKind kind;
  final List<PillarPos> at;
}

class DaeunPeriod {
  const DaeunPeriod({
    required this.ganji,
    required this.age,
    required this.startUtc,
    required this.stemGod,
    required this.branchGod,
  });

  final Ganji ganji;

  /// 전통 방식으로 적는 시작 나이 (대운수 + 10의 배수).
  final int age;

  /// 실제로 바뀌는 때 (3일 = 1년으로 환산).
  final DateTime startUtc;
  final TenGod stemGod;
  final TenGod branchGod;
}

/// 대운: 10년마다 바뀌는 큰 흐름.
class Daeun {
  const Daeun({
    required this.forward,
    required this.jeol,
    required this.daysToJeol,
    required this.startYears,
    required this.number,
    required this.periods,
  });

  /// 순행인지 (양년생 남성·음년생 여성).
  final bool forward;

  /// 세는 기준이 된 절 (순행은 다음 절, 역행은 지난 절).
  final Jeol jeol;
  final double daysToJeol;

  /// 첫 대운이 시작되는 나이 (년). 3일을 1년으로 친다.
  final double startYears;

  /// 대운수 (1~10).
  final int number;
  final List<DaeunPeriod> periods;

  /// [utc]에 지나고 있는 대운의 번호. 첫 대운 전이면 null.
  int? indexAt(DateTime utc) {
    int? found;
    for (var i = 0; i < periods.length; i++) {
      if (!periods[i].startUtc.isAfter(utc)) found = i;
    }
    return found;
  }
}

/// 자리별 가중치 (간이 억부법). 월지가 가장 무겁다.
const _stemWeight = 10.0;
const _branchWeights = <PillarPos, double>{
  PillarPos.year: 10,
  PillarPos.month: 30,
  PillarPos.day: 15,
  PillarPos.hour: 15,
};

/// 신강·신약을 가르는 경계 (나를 돕는 기운의 비중, %).
const kStrongAbove = 55.0;
const kWeakBelow = 45.0;

/// 태어난 달의 계절 (월지 기준: 寅卯辰 봄, 巳午未 여름, 申酉戌 가을, 亥子丑 겨울).
enum Season {
  spring('봄'),
  summer('여름'),
  autumn('가을'),
  winter('겨울');

  const Season(this.label);
  final String label;
}

/// 조후(調候): 태어난 계절의 차고 더움을 고르게 하는 기운.
///
/// 간이 규칙이다. 차고 더움만 보고(겨울은 화, 여름은 수), 봄·가을은 부담이
/// 적다고 본다. 일간과 달마다 따로 정한 옛 표나 마르고 습함은 보지 않는다.
class Johu {
  const Johu(this.season, this.need, this.present);

  final Season season;

  /// 계절을 고르는 오행. 봄·가을은 null.
  final Ohaeng? need;

  /// 그 오행이 여덟 글자에 드러나 있는가.
  final bool present;
}

/// 격국(格局): 월지에서 뽑은 사주의 틀.
///
/// 간이 규칙이다.
/// 1. 월지가 일간의 건록 자리면 건록격, 양간의 제왕 자리면 양인격.
/// 2. 아니면 월지의 본기가 천간에 드러났을 때 본기로, 드러나지 않았으면 드러난
///    중기·여기로, 아무것도 드러나지 않았으면 본기로 잡는다.
/// 3. 그렇게 잡은 글자가 비견·겁재면 비견격·월겁격으로 부른다.
/// 격의 성패(成敗)와 종격·화격 같은 특별한 격은 보지 않는다.
class Gyeokguk {
  const Gyeokguk(
    this.name,
    this.hanja,
    this.god,
    this.stem, {
    required this.revealed,
    this.bySeat = false,
  });

  /// 격의 이름 (정재격 등).
  final String name;
  final String hanja;

  /// 격을 잡은 월지 속의 천간과, 그 천간이 일간에게 갖는 십성.
  final TenGod god;
  final Stem stem;

  /// 그 천간이 년·월·시의 천간에 드러나 있는가 (투출).
  final bool revealed;

  /// 월지가 일간의 건록·제왕 자리라서 붙은 이름인가 (건록격·양인격).
  final bool bySeat;
}

class SajuChart {
  SajuChart._({
    required this.profile,
    required this.pillars,
    required this.solar,
    required this.lunar,
    required this.birthUtc,
    required this.clock,
    required this.legal,
    required this.prevJeol,
    required this.nextJeol,
    required this.notes,
  }) {
    _derive();
  }

  final SajuProfile profile;
  final Pillars pillars;

  /// 양력 생일 (UTC 자정)과 음력 생일 (표 밖이면 null).
  final DateTime solar;
  final LunarDate? lunar;

  /// 태어난 절대 시각. 시각을 모르면 그날 정오로 둔다.
  final DateTime birthUtc;

  /// 일주·시주를 정한 보정 시각 (년월일시분만 쓴다). 시각을 모르면 null.
  final DateTime? clock;

  /// 태어난 때의 한국 법정시.
  final KoreaTime legal;

  /// 태어난 때를 사이에 둔 두 절.
  final Jeol prevJeol;
  final Jeol nextJeol;

  /// 경계에 가깝거나 가정한 것이 있을 때의 안내.
  final List<String> notes;

  bool get hourKnown => pillars.hour != null;

  /// 일간: 사주에서 "나"를 나타내는 글자.
  Stem get dayMaster => pillars.day.stem;

  /// 여덟 글자의 오행 개수 (지지는 본기).
  late final Map<Ohaeng, int> elements;

  /// 자리별 가중치로 본 십성 갈래의 비중 (%, 일간 제외, 합 100).
  late final Map<TenGodGroup, double> groups;

  /// 나를 돕는 기운(비겁 + 인성)의 비중 (%).
  late final double support;
  late final Strength strength;

  /// 균형을 잡아 주는 오행과 그 까닭 (간이 억부법).
  late final Ohaeng helpful;
  late final TenGodGroup helpfulGroup;
  late final String helpfulWhy;

  late final List<Relation> relations;
  late final List<Star> stars;
  late final Daeun? daeun;

  /// 계절로 본 조후와 월지로 본 격국 (둘 다 간이 규칙).
  late final Johu johu;
  late final Gyeokguk gyeokguk;

  /// 가장 많은 오행과 가장 적은 오행 (같으면 상생 순서에서 앞선 것).
  Ohaeng get richest => _rank().first;
  Ohaeng get scarcest => _rank().last;

  List<Ohaeng> _rank() => [...Ohaeng.values]
    ..sort((a, b) {
      final c = elements[b]!.compareTo(elements[a]!);
      return c != 0 ? c : a.index.compareTo(b.index);
    });

  /// [pos]의 천간이 일간에게 갖는 십성. 일간 자신은 null.
  TenGod? stemGod(PillarPos pos) {
    final g = pillars.at(pos);
    if (g == null || pos == PillarPos.day) return null;
    return tenGodOf(dayMaster, g.stem);
  }

  /// [pos]의 지지(본기)가 일간에게 갖는 십성.
  TenGod? branchGod(PillarPos pos) {
    final g = pillars.at(pos);
    return g == null ? null : tenGodOf(dayMaster, g.branch.main);
  }

  /// 일간이 [pos]의 지지에서 놓이는 12운성.
  TwelveStage? stage(PillarPos pos) {
    final g = pillars.at(pos);
    return g == null ? null : twelveStageOf(dayMaster, g.branch);
  }

  void _derive() {
    final positions = pillars.positions;
    final dm = dayMaster;

    final counts = {for (final e in Ohaeng.values) e: 0};
    final weights = {for (final g in TenGodGroup.values) g: 0.0};
    for (final pos in positions) {
      final g = pillars.at(pos)!;
      counts[g.stem.element] = counts[g.stem.element]! + 1;
      counts[g.branch.element] = counts[g.branch.element]! + 1;
      if (pos != PillarPos.day) {
        final sg = groupOf(dm, g.stem.element);
        weights[sg] = weights[sg]! + _stemWeight;
      }
      final bg = groupOf(dm, g.branch.element);
      weights[bg] = weights[bg]! + _branchWeights[pos]!;
    }
    elements = counts;
    final total = weights.values.fold(0.0, (a, b) => a + b);
    groups = {for (final e in weights.entries) e.key: e.value / total * 100};
    support = groups[TenGodGroup.self]! + groups[TenGodGroup.resource]!;
    strength = support >= kStrongAbove
        ? Strength.strong
        : (support <= kWeakBelow ? Strength.weak : Strength.balanced);

    final (group, why) = _pickHelpful();
    helpfulGroup = group;
    helpful = elementOfGroup(dm, group);
    helpfulWhy = why;

    relations = _findRelations(positions);
    stars = _findStars(positions);
    daeun = _buildDaeun();
    johu = _buildJohu();
    gyeokguk = _buildGyeokguk();
  }

  Johu _buildJohu() {
    final season = Season.values[((pillars.month.branch.index + 10) % 12) ~/ 3];
    final need = switch (season) {
      Season.winter => Ohaeng.fire,
      Season.summer => Ohaeng.water,
      _ => null,
    };
    return Johu(season, need, need != null && elements[need]! > 0);
  }

  Gyeokguk _buildGyeokguk() {
    final dm = dayMaster;
    final month = pillars.month.branch;
    final main = month.main;
    // 드러난 천간: 일간을 뺀 년·월·시의 천간
    final shown = <Stem>{
      for (final pos in pillars.positions)
        if (pos != PillarPos.day) pillars.at(pos)!.stem,
    };

    final stage = twelveStageOf(dm, month);
    final seat = stage == TwelveStage.geonrok
        ? ('건록격', '建祿格')
        : (stage == TwelveStage.jewang && dm.yang ? ('양인격', '羊刃格') : null);
    if (seat != null) {
      return Gyeokguk(
        seat.$1,
        seat.$2,
        tenGodOf(dm, main),
        main,
        revealed: shown.contains(main),
        bySeat: true,
      );
    }

    bool isSelf(Stem s) => tenGodOf(dm, s).group == TenGodGroup.self;
    // 본기 다음으로 중기, 여기 순으로 본다. 비견·겁재는 건너뛴다
    Stem? other() {
      for (final s in month.hidden.reversed) {
        if (s != main && shown.contains(s) && !isSelf(s)) return s;
      }
      return null;
    }

    final pick = !isSelf(main) && shown.contains(main)
        ? main
        : (other() ?? main);
    final god = tenGodOf(dm, pick);
    final (name, hanja) = switch (god) {
      TenGod.bigyeon => ('비견격', '比肩格'),
      TenGod.geopjae => ('월겁격', '月劫格'),
      _ => ('${god.label}격', '${god.hanja}格'),
    };
    return Gyeokguk(name, hanja, god, pick, revealed: shown.contains(pick));
  }

  (TenGodGroup, String) _pickHelpful() {
    double w(TenGodGroup g) => groups[g]!;
    switch (strength) {
      case Strength.strong:
        return w(TenGodGroup.resource) > w(TenGodGroup.self)
            ? (TenGodGroup.wealth, '받는 기운(인성)이 넉넉해서, 재성의 기운이 현실에 뿌리내리게 해 줘요.')
            : (TenGodGroup.officer, '내 기운(비겁)이 넉넉해서, 관성의 기운이 방향을 잡아 줘요.');
      case Strength.weak:
        final wealth = w(TenGodGroup.wealth);
        return wealth >= w(TenGodGroup.officer) &&
                wealth >= w(TenGodGroup.output)
            ? (TenGodGroup.self, '다루어야 할 기운(재성)이 커서, 같은 기운(비겁)이 힘을 보태 줘요.')
            : (TenGodGroup.resource, '바깥으로 쓰는 기운이 커서, 인성의 기운이 나를 받쳐 줘요.');
      case Strength.balanced:
        // 고른 사주는 가장 옅은 갈래를 채운다 (같으면 인성 · 비겁 · 식상 · 재성 · 관성 순)
        const order = [
          TenGodGroup.resource,
          TenGodGroup.self,
          TenGodGroup.output,
          TenGodGroup.wealth,
          TenGodGroup.officer,
        ];
        var pick = order.first;
        for (final g in order) {
          if (w(g) < w(pick) - 1e-9) pick = g;
        }
        return (pick, '기운이 고른 편이라, 가장 옅은 기운을 채우면 균형이 더 좋아져요.');
    }
  }

  List<Relation> _findRelations(List<PillarPos> positions) {
    final out = <Relation>[];
    final order = positions.reversed.toList(); // 년 → 시 방향으로 적는다
    for (var i = 0; i < order.length; i++) {
      for (var j = i + 1; j < order.length; j++) {
        final at = [order[i], order[j]];
        final a = pillars.at(order[i])!, b = pillars.at(order[j])!;
        if (stemsCombine(a.stem, b.stem)) {
          out.add(
            Relation(
              RelationKind.stemCombine,
              at,
              '${a.stem.hanja}${b.stem.hanja}',
              element: stemCombineElement(a.stem, b.stem),
            ),
          );
        } else if (stemsClash(a.stem, b.stem)) {
          out.add(
            Relation(
              RelationKind.stemClash,
              at,
              '${a.stem.hanja}${b.stem.hanja}',
            ),
          );
        }
        if (branchesCombine(a.branch, b.branch)) {
          out.add(
            Relation(
              RelationKind.branchCombine,
              at,
              '${a.branch.hanja}${b.branch.hanja}',
            ),
          );
        } else if (branchesClash(a.branch, b.branch)) {
          out.add(
            Relation(
              RelationKind.branchClash,
              at,
              '${a.branch.hanja}${b.branch.hanja}',
            ),
          );
        }
      }
    }
    // 삼합: 한 갈래의 세 지지가 모두 있을 때
    for (var trine = 0; trine < 4; trine++) {
      final members = <Branch, PillarPos>{};
      for (final pos in positions.reversed) {
        final b = pillars.at(pos)!.branch;
        if (trineOf(b) == trine) members.putIfAbsent(b, () => pos);
      }
      if (members.length == 3) {
        out.add(
          Relation(
            RelationKind.trine,
            members.values.toList(),
            members.keys.map((b) => b.hanja).join(),
            element: trineElement(trine),
          ),
        );
      }
    }
    return out;
  }

  List<Star> _findStars(List<PillarPos> positions) {
    final dm = dayMaster;
    List<PillarPos> where(bool Function(PillarPos pos, Branch b) test) => [
      for (final pos in positions.reversed)
        if (test(pos, pillars.at(pos)!.branch)) pos,
    ];

    // 년지와 일지를 기준으로 삼합의 자리를 찾는다. 기준 자신은 세지 않는다.
    List<PillarPos> byTrine(Branch Function(Branch base) target) {
      final found = <PillarPos>{};
      for (final basePos in [PillarPos.year, PillarPos.day]) {
        final t = target(pillars.at(basePos)!.branch);
        found.addAll(where((pos, b) => pos != basePos && b == t));
      }
      return [
        for (final pos in positions.reversed)
          if (found.contains(pos)) pos,
      ];
    }

    final nobles = cheoneulOf(dm);
    final all = [
      Star(StarKind.cheoneul, where((_, b) => nobles.contains(b))),
      Star(StarKind.munchang, where((_, b) => b == munchangOf(dm))),
      Star(StarKind.dohwa, byTrine(dohwaOf)),
      Star(StarKind.yeokma, byTrine(yeokmaOf)),
      Star(StarKind.hwagae, byTrine(hwagaeOf)),
    ];
    return [
      for (final s in all)
        if (s.at.isNotEmpty) s,
    ];
  }

  Daeun? _buildDaeun() {
    final gender = profile.gender;
    if (gender == null) return null;
    final forward = pillars.year.stem.yang == (gender == Gender.male);
    final jeol = forward ? nextJeol : prevJeol;
    final days =
        jeol.utc.difference(birthUtc).inSeconds.abs() / Duration.secondsPerDay;
    final startYears = days / 3; // 3일 = 1년
    final number = startYears.round().clamp(1, 10);
    final base = pillars.month.index;
    return Daeun(
      forward: forward,
      jeol: jeol,
      daysToJeol: days,
      startYears: startYears,
      number: number,
      periods: [
        for (var k = 0; k < 10; k++)
          () {
            final ganji = Ganji.fromIndex(base + (forward ? k + 1 : -(k + 1)));
            return DaeunPeriod(
              ganji: ganji,
              age: number + 10 * k,
              startUtc: birthUtc.add(
                Duration(
                  seconds: ((startYears + 10 * k) * 365.2425 * 86400).round(),
                ),
              ),
              stemGod: tenGodOf(dayMaster, ganji.stem),
              branchGod: tenGodOf(dayMaster, ganji.branch.main),
            );
          }(),
      ],
    );
  }
}

String _two(int v) => v.toString().padLeft(2, '0');
String _hm(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

/// 사주를 세운다. 없는 날짜거나 계산 범위 밖이면 null.
SajuChart? computeSaju(SajuProfile profile) {
  final solar = profile.solarDate;
  if (solar == null || solar.year < 1600 || solar.year > 2400) return null;
  final minute = profile.minuteOfDay;
  final known = minute != null;
  final notes = <String>[];

  // 한국의 시계가 가리킨 시각 → 절대 시각
  final wall = DateTime.utc(
    solar.year,
    solar.month,
    solar.day,
    known ? minute ~/ 60 : 12,
    known ? minute % 60 : 0,
  );
  final legal = koreaTimeAt(wall);
  final birthUtc = wall.subtract(Duration(minutes: legal.offsetMinutes));

  DateTime? clock;
  if (known) {
    clock = profile.localMeanTime
        ? birthUtc.add(const Duration(minutes: kLocalMeanOffsetMinutes))
        : wall.subtract(Duration(minutes: legal.dstMinutes));
  }

  final pillars = pillarsAt(
    utc: birthUtc,
    local: clock ?? wall,
    hourKnown: known,
    lateZiSameDay: profile.lateZiSameDay,
  );
  final prev = jeolAtOrBefore(birthUtc);
  final next = jeolAfter(birthUtc);

  if (!known) {
    notes.add('태어난 시각을 몰라 시주 없이 풀었어요. 일주는 넣은 날짜 그대로 봤어요.');
    // 그날 안에 절이 들면 시각에 따라 월주가 달라진다
    for (final j in [prev, next]) {
      final at = j.utc.add(Duration(minutes: legal.offsetMinutes));
      if (at.year == wall.year &&
          at.month == wall.month &&
          at.day == wall.day) {
        notes.add(
          '태어난 날 ${_hm(at)}에 ${j.name}이 들어요. '
          '그 전에 태어났는지 뒤에 태어났는지에 따라 월주'
          '${j.month == 2 ? '와 년주' : ''}가 달라져요. 지금은 정오로 보고 풀었어요.',
        );
      }
    }
  } else {
    if (legal.dstMinutes > 0) {
      notes.add('서머타임이 시행되던 때라 1시간을 되돌려 계산했어요.');
    }
    for (final j in [prev, next]) {
      final gap = j.utc.difference(birthUtc).inMinutes.abs();
      if (gap <= 30) {
        notes.add(
          '${j.name}이 드는 때와 $gap분 차이예요. 태어난 시각이 조금만 달라도 월주'
          '${j.month == 2 ? '와 년주' : ''}가 바뀌어요.',
        );
      }
    }
    final c = clock!;
    final intoBlock = ((c.hour + 1) % 2) * 60 + c.minute; // 시진이 시작된 뒤 지난 분
    final edge = intoBlock < 120 - intoBlock ? intoBlock : 120 - intoBlock;
    if (edge <= 10) {
      notes.add('시주가 바뀌는 경계와 $edge분 차이예요. 태어난 시각이 조금 다르면 시주가 달라져요.');
    }
    if (c.hour == 23) {
      notes.add(
        profile.lateZiSameDay
            ? '밤 11시 뒤에 태어나, 야자시로 보고 일주를 그날 것으로 잡았어요.'
            : '밤 11시 뒤에 태어나, 자시부터 다음 날로 보고 일주를 잡았어요. '
                  '야자시를 따로 보는 방식에서는 일주가 하루 앞이에요.',
      );
    }
  }

  return SajuChart._(
    profile: profile,
    pillars: pillars,
    solar: solar,
    lunar: solarToLunar(solar.year, solar.month, solar.day),
    birthUtc: birthUtc,
    clock: clock,
    legal: legal,
    prevJeol: prev,
    nextJeol: next,
    notes: notes,
  );
}

// ── 흐르는 운: 세운 · 월운 · 일진 ───────────────────────────────────

enum FortuneScope {
  year('올해', '세운', '歲運'),
  month('이번 달', '월운', '月運'),
  day('오늘', '일진', '日辰');

  const FortuneScope(this.label, this.term, this.hanja);
  final String label;
  final String term;
  final String hanja;
}

class Fortune {
  const Fortune({
    required this.scope,
    required this.ganji,
    required this.stemGod,
    required this.branchGod,
    required this.level,
    required this.helpful,
    required this.combine,
    required this.clash,
  });

  final FortuneScope scope;
  final Ganji ganji;
  final TenGod stemGod;
  final TenGod branchGod;

  /// 나와 맞는 정도 (2~5). 간이 규칙: 보완 오행이 오면 +1, 일지와 합이면 +1, 충이면 −1.
  final int level;

  /// 보완 오행이 들어오는지, 일지와 합·충인지.
  final bool helpful;
  final bool combine;
  final bool clash;
}

Fortune fortuneOf(SajuChart chart, FortuneScope scope, Ganji ganji) {
  final dayBranch = chart.pillars.day.branch;
  final helpful =
      ganji.stem.element == chart.helpful ||
      ganji.branch.element == chart.helpful;
  final combine = branchesCombine(ganji.branch, dayBranch);
  final clash = branchesClash(ganji.branch, dayBranch);
  final level = 3 + (helpful ? 1 : 0) + (combine ? 1 : 0) - (clash ? 1 : 0);
  return Fortune(
    scope: scope,
    ganji: ganji,
    stemGod: tenGodOf(chart.dayMaster, ganji.stem),
    branchGod: tenGodOf(chart.dayMaster, ganji.branch.main),
    level: level.clamp(2, 5),
    helpful: helpful,
    combine: combine,
    clash: clash,
  );
}

/// [now](기기의 현지 시각)의 세운 · 월운 · 일진.
List<Fortune> fortunesAt(SajuChart chart, DateTime now) {
  final p = pillarsAt(
    utc: now.toUtc(),
    local: DateTime.utc(now.year, now.month, now.day),
    hourKnown: false,
  );
  return [
    fortuneOf(chart, FortuneScope.year, p.year),
    fortuneOf(chart, FortuneScope.month, p.month),
    fortuneOf(chart, FortuneScope.day, p.day),
  ];
}
