// 천간·지지·오행과 그 사이의 관계: 십성, 12운성, 지장간, 합충, 신살.
//
// 여기에는 유파에 따라 갈리지 않는 표만 둔다. 계산 순서와 간이 규칙은 saju.dart 에 있다.

/// 오행. 순서가 상생 순서다 (목 → 화 → 토 → 금 → 수 → 목).
enum Ohaeng {
  wood('목', '木', '나무'),
  fire('화', '火', '불'),
  earth('토', '土', '흙'),
  metal('금', '金', '쇠'),
  water('수', '水', '물');

  const Ohaeng(this.label, this.hanja, this.nature);
  final String label;
  final String hanja;
  final String nature;

  /// 내가 낳는 기운 (상생).
  Ohaeng get generates => values[(index + 1) % 5];

  /// 내가 누르는 기운 (상극).
  Ohaeng get controls => values[(index + 2) % 5];

  /// 나를 누르는 기운.
  Ohaeng get controlledBy => values[(index + 3) % 5];

  /// 나를 낳는 기운.
  Ohaeng get generatedBy => values[(index + 4) % 5];
}

/// 천간.
enum Stem {
  gap('갑', '甲'),
  eul('을', '乙'),
  byeong('병', '丙'),
  jeong('정', '丁'),
  mu('무', '戊'),
  gi('기', '己'),
  gyeong('경', '庚'),
  sin('신', '辛'),
  im('임', '壬'),
  gye('계', '癸');

  const Stem(this.label, this.hanja);
  final String label;
  final String hanja;

  Ohaeng get element => Ohaeng.values[index ~/ 2];
  bool get yang => index.isEven;
}

const _branchElements = [
  Ohaeng.water, Ohaeng.earth, Ohaeng.wood, Ohaeng.wood, //
  Ohaeng.earth, Ohaeng.fire, Ohaeng.fire, Ohaeng.earth,
  Ohaeng.metal, Ohaeng.metal, Ohaeng.earth, Ohaeng.water,
];

/// 지장간 (여기 · 중기 · 정기 순). 마지막이 본기다.
const _hiddenStems = <List<Stem>>[
  [Stem.im, Stem.gye], // 子
  [Stem.gye, Stem.sin, Stem.gi], // 丑
  [Stem.mu, Stem.byeong, Stem.gap], // 寅
  [Stem.gap, Stem.eul], // 卯
  [Stem.eul, Stem.gye, Stem.mu], // 辰
  [Stem.mu, Stem.gyeong, Stem.byeong], // 巳
  [Stem.byeong, Stem.gi, Stem.jeong], // 午
  [Stem.jeong, Stem.eul, Stem.gi], // 未
  [Stem.mu, Stem.im, Stem.gyeong], // 申
  [Stem.gyeong, Stem.sin], // 酉
  [Stem.sin, Stem.jeong, Stem.mu], // 戌
  [Stem.mu, Stem.gap, Stem.im], // 亥
];

/// 지지.
enum Branch {
  ja('자', '子', '쥐'),
  chuk('축', '丑', '소'),
  in_('인', '寅', '호랑이'),
  myo('묘', '卯', '토끼'),
  jin('진', '辰', '용'),
  sa('사', '巳', '뱀'),
  o('오', '午', '말'),
  mi('미', '未', '양'),
  sin('신', '申', '원숭이'),
  yu('유', '酉', '닭'),
  sul('술', '戌', '개'),
  hae('해', '亥', '돼지');

  const Branch(this.label, this.hanja, this.animal);
  final String label;
  final String hanja;
  final String animal;

  Ohaeng get element => _branchElements[index];

  /// 지장간 (여기 · 중기 · 정기 순).
  List<Stem> get hidden => _hiddenStems[index];

  /// 본기: 십성과 음양은 이 천간으로 본다.
  Stem get main => _hiddenStems[index].last;
}

/// 간지 한 쌍 (60갑자의 하나).
class Ganji {
  const Ganji(this.stem, this.branch);

  /// 60갑자 번호 (甲子 = 0).
  factory Ganji.fromIndex(int index) {
    final i = index % 60;
    return Ganji(Stem.values[i % 10], Branch.values[i % 12]);
  }

  final Stem stem;
  final Branch branch;

  int get index => (6 * stem.index - 5 * branch.index) % 60;

  String get label => '${stem.label}${branch.label}';
  String get hanja => '${stem.hanja}${branch.hanja}';

  @override
  bool operator ==(Object other) =>
      other is Ganji && other.stem == stem && other.branch == branch;

  @override
  int get hashCode => index;

  @override
  String toString() => hanja;
}

// ── 십성 ──────────────────────────────────────────────────────────

/// 십성을 다섯으로 묶은 갈래.
enum TenGodGroup {
  self('비겁', '比劫', '나와 같은 기운'),
  output('식상', '食傷', '내가 낳는 기운'),
  wealth('재성', '財星', '내가 다루는 기운'),
  officer('관성', '官星', '나를 다듬는 기운'),
  resource('인성', '印星', '나를 돕는 기운');

  const TenGodGroup(this.label, this.hanja, this.meaning);
  final String label;
  final String hanja;
  final String meaning;
}

/// 십성 (일간과 다른 글자의 관계).
enum TenGod {
  bigyeon('비견', '比肩'),
  geopjae('겁재', '劫財'),
  siksin('식신', '食神'),
  sanggwan('상관', '傷官'),
  pyeonjae('편재', '偏財'),
  jeongjae('정재', '正財'),
  pyeongwan('편관', '偏官'),
  jeonggwan('정관', '正官'),
  pyeonin('편인', '偏印'),
  jeongin('정인', '正印');

  const TenGod(this.label, this.hanja);
  final String label;
  final String hanja;

  TenGodGroup get group => TenGodGroup.values[index ~/ 2];
}

/// 일간 [day]에서 본 천간 [other]의 십성.
TenGod tenGodOf(Stem day, Stem other) {
  // 0 같은 오행, 1 내가 낳음, 2 내가 누름, 3 나를 누름, 4 나를 낳음
  final relation = (other.element.index - day.element.index) % 5;
  return TenGod.values[relation * 2 + (day.yang == other.yang ? 0 : 1)];
}

/// 오행 [e]가 일간 [day]에게 어느 갈래인지.
TenGodGroup groupOf(Stem day, Ohaeng e) =>
    TenGodGroup.values[(e.index - day.element.index) % 5];

/// 일간 [day]에게 갈래 [group]에 해당하는 오행.
Ohaeng elementOfGroup(Stem day, TenGodGroup group) =>
    Ohaeng.values[(day.element.index + group.index) % 5];

// ── 12운성 ────────────────────────────────────────────────────────

enum TwelveStage {
  jangsaeng('장생'),
  mogyok('목욕'),
  gwandae('관대'),
  geonrok('건록'),
  jewang('제왕'),
  soe('쇠'),
  byeong('병'),
  sa('사'),
  myo('묘'),
  jeol('절'),
  tae('태'),
  yang('양');

  const TwelveStage(this.label);
  final String label;
}

/// 천간마다 장생이 되는 지지: 甲亥 乙午 丙寅 丁酉 戊寅 己酉 庚巳 辛子 壬申 癸卯.
const _jangsaeng = [11, 6, 2, 9, 2, 9, 5, 0, 8, 3];

/// 천간 [stem]이 지지 [branch]에서 놓이는 12운성. 양간은 순행, 음간은 역행.
TwelveStage twelveStageOf(Stem stem, Branch branch) {
  final start = _jangsaeng[stem.index];
  final step = stem.yang ? branch.index - start : start - branch.index;
  return TwelveStage.values[step % 12];
}

// ── 합 · 충 ───────────────────────────────────────────────────────

/// 천간합 (甲己 乙庚 丙辛 丁壬 戊癸).
bool stemsCombine(Stem a, Stem b) => (a.index - b.index).abs() == 5;

/// 천간합이 이루는 오행 (甲己 토, 乙庚 금, 丙辛 수, 丁壬 목, 戊癸 화).
Ohaeng stemCombineElement(Stem a, Stem b) =>
    Ohaeng.values[((a.index < b.index ? a.index : b.index) + 2) % 5];

/// 천간충 (甲庚 乙辛 丙壬 丁癸).
bool stemsClash(Stem a, Stem b) => (a.index - b.index).abs() == 6;

/// 지지 육합 (子丑 寅亥 卯戌 辰酉 巳申 午未).
bool branchesCombine(Branch a, Branch b) => (a.index + b.index) % 12 == 1;

/// 지지충 (子午 丑未 寅申 卯酉 辰戌 巳亥).
bool branchesClash(Branch a, Branch b) => (a.index - b.index).abs() == 6;

/// 삼합의 갈래: 0 申子辰(수), 1 巳酉丑(금), 2 寅午戌(화), 3 亥卯未(목).
int trineOf(Branch b) => b.index % 4;

const _trineElements = [Ohaeng.water, Ohaeng.metal, Ohaeng.fire, Ohaeng.wood];

Ohaeng trineElement(int trine) => _trineElements[trine];

// ── 신살 ──────────────────────────────────────────────────────────

// 삼합 갈래마다의 도화·역마·화개 자리
const _dohwa = [Branch.yu, Branch.o, Branch.myo, Branch.ja];
const _yeokma = [Branch.in_, Branch.hae, Branch.sin, Branch.sa];
const _hwagae = [Branch.jin, Branch.chuk, Branch.sul, Branch.mi];

/// [base]가 속한 삼합 기준의 도화(桃花).
Branch dohwaOf(Branch base) => _dohwa[trineOf(base)];

/// [base]가 속한 삼합 기준의 역마(驛馬).
Branch yeokmaOf(Branch base) => _yeokma[trineOf(base)];

/// [base]가 속한 삼합 기준의 화개(華蓋).
Branch hwagaeOf(Branch base) => _hwagae[trineOf(base)];

/// 천을귀인: 甲戊庚 丑未, 乙己 子申, 丙丁 亥酉, 辛 午寅, 壬癸 巳卯.
const _cheoneul = <List<Branch>>[
  [Branch.chuk, Branch.mi], // 甲
  [Branch.ja, Branch.sin], // 乙
  [Branch.hae, Branch.yu], // 丙
  [Branch.hae, Branch.yu], // 丁
  [Branch.chuk, Branch.mi], // 戊
  [Branch.ja, Branch.sin], // 己
  [Branch.chuk, Branch.mi], // 庚
  [Branch.o, Branch.in_], // 辛
  [Branch.sa, Branch.myo], // 壬
  [Branch.sa, Branch.myo], // 癸
];

List<Branch> cheoneulOf(Stem day) => _cheoneul[day.index];

/// 문창귀인: 甲巳 乙午 丙申 丁酉 戊申 己酉 庚亥 辛子 壬寅 癸卯.
const _munchang = [
  Branch.sa, Branch.o, Branch.sin, Branch.yu, Branch.sin, //
  Branch.yu, Branch.hae, Branch.ja, Branch.in_, Branch.myo,
];

Branch munchangOf(Stem day) => _munchang[day.index];
