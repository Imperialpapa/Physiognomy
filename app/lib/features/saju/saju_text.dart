import '../physiognomy/innate.dart' show FaceType;
import 'ganji.dart';
import 'saju.dart';

// 사주 풀이 문장.
//
// 앱의 콘텐츠 원칙(설계서 6.3절)을 그대로 따른다.
// - 타고난 것은 긍정·중립으로만 푼다. 단정하지 않는다.
// - 조심할 흐름은 어떻게 지나가면 좋은지와 함께 전한다.

const String kSajuDisclaimer =
    '전통 명리 해석에 따른 오락용 풀이예요. 중요한 결정은 운세에 맡기지 마세요. '
    '생년월일은 이 기기에만 저장됩니다.';

class DayMasterText {
  const DayMasterText(this.symbol, this.text);

  /// 일간을 빗대는 자연물.
  final String symbol;
  final String text;
}

const dayMasterTexts = <Stem, DayMasterText>{
  Stem.gap: DayMasterText(
    '큰 나무',
    '곧게 뻗어 오르는 기운이에요. 시작하는 힘과 이끄는 힘, 굽히지 않는 원칙이 강점으로 풀려요.',
  ),
  Stem.eul: DayMasterText(
    '덩굴과 화초',
    '부드럽게 뻗어 가는 기운이에요. 어디서든 뿌리내리는 적응력과 섬세한 감각, 끈질긴 생명력이 강점으로 풀려요.',
  ),
  Stem.byeong: DayMasterText(
    '태양',
    '세상을 두루 비추는 기운이에요. 밝고 솔직하며, 열정과 표현력으로 사람을 모으는 힘이 강점으로 풀려요.',
  ),
  Stem.jeong: DayMasterText(
    '촛불과 등불',
    '어둠을 밝히는 따뜻한 불이에요. 섬세한 배려와 집중력, 은근히 오래가는 열정이 강점으로 풀려요.',
  ),
  Stem.mu: DayMasterText(
    '큰 산',
    '묵직하게 자리를 지키는 기운이에요. 믿음직함과 포용력, 흔들리지 않는 중심이 강점으로 풀려요.',
  ),
  Stem.gi: DayMasterText(
    '기름진 논밭',
    '만물을 길러 내는 흙이에요. 꼼꼼한 살핌과 실속, 사람과 일을 키워 내는 힘이 강점으로 풀려요.',
  ),
  Stem.gyeong: DayMasterText(
    '무쇠와 바위',
    '단단하고 곧은 기운이에요. 결단력과 의리, 맺고 끊음이 분명한 것이 강점으로 풀려요.',
  ),
  Stem.sin: DayMasterText(
    '보석',
    '다듬어져 빛나는 기운이에요. 예리한 감각과 높은 완성도, 깔끔한 기준이 강점으로 풀려요.',
  ),
  Stem.im: DayMasterText(
    '큰 강과 바다',
    '막힘없이 흐르는 큰 물이에요. 넓은 시야와 지혜, 무엇이든 품는 대담함이 강점으로 풀려요.',
  ),
  Stem.gye: DayMasterText(
    '비와 이슬',
    '스며들어 적시는 물이에요. 직관과 공감, 조용히 스며드는 지혜가 강점으로 풀려요.',
  ),
};

/// 일간의 이름. 예: "丙火 · 태양".
String dayMasterTitle(Stem s) =>
    '${s.hanja}${s.element.hanja} · ${dayMasterTexts[s]!.symbol}';

/// 오행의 덕목.
const elementVirtues = <Ohaeng, String>{
  Ohaeng.wood: '성장 · 시작 · 어짊(仁)',
  Ohaeng.fire: '열정 · 표현 · 예의(禮)',
  Ohaeng.earth: '믿음 · 중심 · 포용(信)',
  Ohaeng.metal: '결단 · 원칙 · 의리(義)',
  Ohaeng.water: '지혜 · 유연함 · 소통(智)',
};

const _richTexts = <Ohaeng, String>{
  Ohaeng.wood: '나무의 기운이 넉넉해 새로 시작하고 키워 가는 힘이 좋아요.',
  Ohaeng.fire: '불의 기운이 넉넉해 표현이 시원하고 사람을 끄는 밝음이 있어요.',
  Ohaeng.earth: '흙의 기운이 넉넉해 믿음직하고 중심을 지키는 힘이 좋아요.',
  Ohaeng.metal: '쇠의 기운이 넉넉해 맺고 끊음이 분명하고 완성도를 챙겨요.',
  Ohaeng.water: '물의 기운이 넉넉해 생각이 깊고 흐름을 읽는 눈이 좋아요.',
};

/// 그 오행을 생활에서 채우는 방법.
const elementTips = <Ohaeng, String>{
  Ohaeng.wood: '산책과 식물, 새로운 배움처럼 "자라는 것"을 가까이하면 좋아요.',
  Ohaeng.fire: '햇볕과 운동, 사람들 앞에서 표현하는 자리가 기운을 채워 줘요.',
  Ohaeng.earth: '규칙적인 식사와 정리, 한곳에 머무는 시간이 중심을 잡아 줘요.',
  Ohaeng.metal: '마감과 정리, 기준을 세워 매듭짓는 습관이 힘이 돼요.',
  Ohaeng.water: '충분한 휴식과 물가, 조용히 생각을 적는 시간이 도움이 돼요.',
};

/// 오행 분포를 풀어 쓴다.
String elementBalanceText(SajuChart c) {
  final rich = c.richest, scarce = c.scarcest;
  final most = c.elements[rich]!, least = c.elements[scarce]!;
  if (most - least <= 1) {
    return '다섯 기운이 고르게 섞여 있어요. 어느 한쪽으로 치우치지 않아 상황에 맞춰 쓰는 폭이 넓어요.';
  }
  final tail = least == 0
      ? '${scarce.label}(${scarce.hanja})의 기운은 글자로 드러나 있지 않아요.'
      : '${scarce.label}(${scarce.hanja})의 기운이 가장 옅어요($least개).';
  return '${rich.label}(${rich.hanja})의 기운이 가장 많고($most개), $tail '
      '${_richTexts[rich]}';
}

class Lucky {
  const Lucky(this.colors, this.direction, this.numbers, this.season);
  final String colors;
  final String direction;
  final String numbers;
  final String season;
}

/// 오행에 딸린 색 · 방향 · 수 · 계절 (전통 배속).
const luckyOf = <Ohaeng, Lucky>{
  Ohaeng.wood: Lucky('초록 · 청록', '동쪽', '3 · 8', '봄'),
  Ohaeng.fire: Lucky('붉은색 · 주황', '남쪽', '2 · 7', '여름'),
  Ohaeng.earth: Lucky('노란색 · 황토색', '중앙', '5 · 10', '환절기'),
  Ohaeng.metal: Lucky('흰색 · 은빛', '서쪽', '4 · 9', '가을'),
  Ohaeng.water: Lucky('검정 · 남색', '북쪽', '1 · 6', '겨울'),
};

const strengthTexts = <Strength, String>{
  Strength.strong:
      '일간의 힘이 넉넉한 편이에요. 주관이 뚜렷하고 밀고 나가는 힘이 좋아, 그 힘을 쓸 무대가 있을 때 빛나요.',
  Strength.balanced: '일간의 힘이 한쪽으로 치우치지 않은 편이에요. 밀 때와 물러설 때를 가리는 균형 감각이 좋아요.',
  Strength.weak:
      '일간이 섬세한 편이에요. 주변의 흐름을 잘 읽고 맞춰 가는 감각이 좋아, 든든한 편과 배움이 있을 때 힘이 실려요.',
};

const groupTexts = <TenGodGroup, String>{
  TenGodGroup.self: '자립심과 추진력이 강하고, 뜻 맞는 동료와 함께할 때 힘이 커지는 구성이에요.',
  TenGodGroup.output: '생각을 말과 작품으로 풀어내는 표현력, 재주와 아이디어가 돋보이는 구성이에요.',
  TenGodGroup.wealth: '현실 감각과 살림 솜씨가 좋고, 기회를 결과로 바꾸는 힘이 있는 구성이에요.',
  TenGodGroup.officer: '책임감과 절제가 있고, 조직과 규칙 안에서 인정받는 힘이 있는 구성이에요.',
  TenGodGroup.resource: '배우고 받아들이는 힘이 좋고, 윗사람과 문서의 도움이 따르는 구성이에요.',
};

/// 비중이 가장 큰 십성 갈래 (같으면 앞선 것).
TenGodGroup dominantGroup(SajuChart c) {
  var best = TenGodGroup.values.first;
  for (final g in TenGodGroup.values) {
    if (c.groups[g]! > c.groups[best]! + 1e-9) best = g;
  }
  return best;
}

class GodTheme {
  const GodTheme(this.keyword, this.text);
  final String keyword;
  final String text;
}

/// 운에서 만나는 십성의 뜻.
const godThemes = <TenGod, GodTheme>{
  TenGod.bigyeon: GodTheme('자립', '내 힘으로 서고, 뜻 맞는 사람과 나란히 가는 흐름이에요.'),
  TenGod.geopjae: GodTheme(
    '승부',
    '추진력과 경쟁심이 붙는 흐름이에요. 큰 지출과 무리한 승부는 한 번 더 살펴요.',
  ),
  TenGod.siksin: GodTheme('여유', '재능을 편하게 펼치고, 먹고 누리는 복이 따르는 흐름이에요.'),
  TenGod.sanggwan: GodTheme('변화', '틀을 깨는 생각과 말솜씨가 빛나는 흐름이에요. 말은 한 번 더 골라요.'),
  TenGod.pyeonjae: GodTheme('기회', '움직일수록 재물과 인연의 기회가 넓어지는 흐름이에요.'),
  TenGod.jeongjae: GodTheme('결실', '꾸준히 쌓은 것이 재물과 신용으로 돌아오는 흐름이에요.'),
  TenGod.pyeongwan: GodTheme('도전', '큰 과제와 책임이 주어지는 흐름이에요. 넘어서면 한 단계 올라서요.'),
  TenGod.jeonggwan: GodTheme('명예', '인정받고 자리가 잡히는 흐름이에요. 원칙을 지키는 것이 힘이 돼요.'),
  TenGod.pyeonin: GodTheme('탐구', '새로운 배움과 직관이 깊어지는 흐름이에요. 혼자 파고드는 시간이 약이 돼요.'),
  TenGod.jeongin: GodTheme('배움', '윗사람과 문서의 도움이 따르고 마음이 안정되는 흐름이에요.'),
};

/// 그 십성 갈래의 날에 힘이 실리는 쪽.
const groupFocus = <TenGodGroup, String>{
  TenGodGroup.self: '사람과 협력',
  TenGodGroup.output: '표현과 창작',
  TenGodGroup.wealth: '재물과 성과',
  TenGodGroup.officer: '일과 책임',
  TenGodGroup.resource: '배움과 휴식',
};

/// 그 십성의 날에 해 보면 좋은 일 한 가지.
const godTips = <TenGod, String>{
  TenGod.bigyeon: '혼자 끌어안던 일을 믿는 사람과 나눠 보세요.',
  TenGod.geopjae: '남과 겨루기보다 내 속도를 지키고, 큰 결제는 하루 미뤄 보세요.',
  TenGod.siksin: '좋아하는 것을 만들거나 맛있는 한 끼를 챙겨 보세요.',
  TenGod.sanggwan: '떠오른 생각을 적어 두고, 말하기 전에 한 번 다듬어 보세요.',
  TenGod.pyeonjae: '미뤄 둔 연락이나 제안을 먼저 건네 보세요.',
  TenGod.jeongjae: '가계부나 할 일 목록처럼 쌓아 온 것을 점검해 보세요.',
  TenGod.pyeongwan: '가장 부담스러운 일 하나를 먼저 끝내 보세요.',
  TenGod.jeonggwan: '약속과 규칙을 지키는 작은 일에 정성을 들여 보세요.',
  TenGod.pyeonin: '낯선 분야의 글이나 강의를 하나 들여다보세요.',
  TenGod.jeongin: '조언을 구하거나, 푹 쉬며 채우는 시간을 가져 보세요.',
};

// ── 대가의 다른 관점 ─────────────────────────────────────────────
//
// 억부(抑扶)의 눈으로 같은 사주를 다시 읽는다: 넘치는 것은 덜고(抑),
// 모자란 것은 채운다(扶). 좋은 면에는 겸손한 대응을, 아쉬운 면에는
// 보완하는 대응을 반드시 함께 붙인다. 아쉬운 면은 정해진 운명이 아니라
// "그러기 쉬운 쪽"으로만 쓰고, 건강·사고·수명 같은 단정은 하지 않는다.

/// 관심 포인트 하나: 사주에서 읽은 면과 그에 대한 대응.
class MasterPoint {
  const MasterPoint(this.point, this.response);

  /// 핵심 요약.
  final String point;

  /// 그 면을 대하는 법.
  final String response;
}

class MasterView {
  const MasterView(this.bright, this.shadow);

  /// 긍정적인 면과 겸손한 대응.
  final List<MasterPoint> bright;

  /// 부정적인 면과 보완하는 대응.
  final List<MasterPoint> shadow;
}

const kMasterViewIntro =
    '옛 명리의 대가들은 사주의 좋고 나쁨을 가르기보다, 넘치는 것은 덜고(抑) '
    '모자란 것은 채우라(扶)고 했어요. 같은 사주를 그 눈으로 다시 읽으면 이래요.';

const _strengthBright = <Strength, MasterPoint>{
  Strength.strong: MasterPoint(
    '일간의 힘이 넉넉해 주관과 추진력이 뚜렷해요.',
    '힘이 있을수록 먼저 묻고 들어요. 내 뜻을 반 박자 늦추면 따르는 사람이 늘어요.',
  ),
  Strength.balanced: MasterPoint(
    '기운이 한쪽으로 쏠리지 않아 어느 자리에서나 잘 어울려요.',
    '균형은 저절로 지켜지지 않아요. 잘 풀릴 때일수록 평소의 생활 리듬을 그대로 지켜요.',
  ),
  Strength.weak: MasterPoint(
    '주변의 기운을 잘 받아들이는 섬세함과 조율하는 힘이 있어요.',
    '받은 도움을 당연하게 여기지 않고 고마움을 말로 전하면 인연이 오래가요.',
  ),
};

const _strengthShadow = <Strength, MasterPoint>{
  Strength.strong: MasterPoint(
    '뜻이 강한 만큼 밀어붙이다 주변과 부딪치기 쉬워요.',
    '정하기 전에 한 사람의 의견을 더 듣고, 남는 힘은 일과 운동으로 풀어내요.',
  ),
  Strength.balanced: MasterPoint(
    '뚜렷한 쏠림이 없어 정해야 할 때 머뭇거리기 쉬워요.',
    '기한을 먼저 정해 두고, 작은 일부터 스스로 정하는 연습을 해요.',
  ),
  Strength.weak: MasterPoint(
    '일이 몰리면 쉽게 지치고 남의 뜻에 끌려가기 쉬워요.',
    '할 일의 가짓수를 줄이고, 믿는 사람과 익숙한 자리에서 힘을 채워요.',
  ),
};

const _groupBright = <TenGodGroup, MasterPoint>{
  TenGodGroup.self: MasterPoint(
    '자립심이 강하고, 동료와 나란히 갈 때 힘이 커져요.',
    '공은 함께한 사람에게 먼저 돌려요. 내 몫은 그 뒤에 따라와요.',
  ),
  TenGodGroup.output: MasterPoint(
    '표현력과 재주, 아이디어가 돋보여요.',
    '재주는 드러내기보다 쓰임으로 보여 줘요. 남의 생각을 먼저 칭찬하면 내 말에 무게가 실려요.',
  ),
  TenGodGroup.wealth: MasterPoint(
    '현실 감각이 좋고 기회를 결과로 바꾸는 힘이 있어요.',
    '얻은 것을 내 솜씨만으로 여기지 않고, 나눌 몫을 먼저 떼어 두면 복이 오래 머물러요.',
  ),
  TenGodGroup.officer: MasterPoint(
    '책임감과 절제가 있어 맡은 자리에서 믿음을 얻어요.',
    '인정받을수록 자리를 낮춰요. 원칙은 나에게 먼저, 남에게는 너그럽게 써요.',
  ),
  TenGodGroup.resource: MasterPoint(
    '배우고 받아들이는 힘이 좋고 윗사람의 도움이 따라요.',
    '아는 것을 내세우기보다 배운 것을 나눠요. 가르쳐 준 사람을 기억하는 것이 힘이 돼요.',
  ),
};

const _groupShadow = <TenGodGroup, MasterPoint>{
  TenGodGroup.self: MasterPoint(
    '내 방식을 고집하거나 경쟁에 힘을 쓰기 쉬워요.',
    '역할과 몫을 미리 나눠 정해 두면 부딪침이 줄어요.',
  ),
  TenGodGroup.output: MasterPoint(
    '말이 앞서거나, 일을 벌여 놓고 마무리가 약해지기 쉬워요.',
    '시작할 때 끝낼 날을 먼저 정하고, 중요한 말은 하루 묵혀요.',
  ),
  TenGodGroup.wealth: MasterPoint(
    '성과와 실속을 좇다 몸과 마음의 쉼을 놓치기 쉬워요.',
    '쉬는 시간을 일정에 먼저 적고, 큰 결정은 믿는 사람과 상의해요.',
  ),
  TenGodGroup.officer: MasterPoint(
    '책임을 혼자 지고 스스로를 몰아붙이기 쉬워요.',
    '할 일을 덜어 내는 날을 정하고, 도움을 청하는 연습을 해요.',
  ),
  TenGodGroup.resource: MasterPoint(
    '생각이 많아 실행이 늦어지거나 기대는 마음이 커지기 쉬워요.',
    '완벽하지 않아도 작은 것부터 먼저 해 보고, 결과에서 배워요.',
  ),
};

const _richBright = <Ohaeng, MasterPoint>{
  Ohaeng.wood: MasterPoint(
    '새로 시작하고 키워 가는 힘이 넉넉해요.',
    '앞서 나갈 때 뒤따르는 사람의 속도를 살펴요.',
  ),
  Ohaeng.fire: MasterPoint(
    '밝고 시원한 표현력이 넉넉해요.',
    '주목받는 자리에서 한 걸음 물러나 다른 사람을 비춰 줘요.',
  ),
  Ohaeng.earth: MasterPoint(
    '믿음직하게 중심을 지키는 힘이 넉넉해요.',
    '내가 옳다고 느낄 때일수록 다른 길도 있음을 인정해요.',
  ),
  Ohaeng.metal: MasterPoint(
    '맺고 끊는 결단력이 넉넉해요.',
    '옳은 말일수록 부드럽게 건네요. 기준은 칼이 아니라 자로 써요.',
  ),
  Ohaeng.water: MasterPoint(
    '깊이 생각하고 흐름을 읽는 지혜가 넉넉해요.',
    '먼저 알아챈 것은 조용히 나누고, 끝까지 들어 주는 여유를 가져요.',
  ),
};

const _scarceShadow = <Ohaeng, String>{
  Ohaeng.wood: '새로 시작하는 일에 뜸을 들이기 쉬워요.',
  Ohaeng.fire: '마음을 드러내고 표현하는 데 서툴기 쉬워요.',
  Ohaeng.earth: '한곳에 뿌리내리는 꾸준함이 흔들리기 쉬워요.',
  Ohaeng.metal: '맺고 끊는 결정이 늦어지기 쉬워요.',
  Ohaeng.water: '쉬어 가며 돌아보는 여유가 모자라기 쉬워요.',
};

/// 같은 사주를 억부의 눈으로 다시 읽은 핵심 요약 (양쪽 세 가지씩).
MasterView masterView(SajuChart c) {
  final group = dominantGroup(c);
  final rich = c.richest;
  final scarce = c.scarcest;
  final richBright = _richBright[rich]!;
  final scarceName = '${scarce.label}(${scarce.hanja})';
  return MasterView(
    [
      _strengthBright[c.strength]!,
      _groupBright[group]!,
      MasterPoint(
        '${rich.label}(${rich.hanja})의 기운으로 ${richBright.point}',
        richBright.response,
      ),
    ],
    [
      _strengthShadow[c.strength]!,
      _groupShadow[group]!,
      MasterPoint(
        c.elements[scarce] == 0
            ? '$scarceName의 기운이 글자로 드러나 있지 않아 ${_scarceShadow[scarce]}'
            : '$scarceName의 기운이 옅어 ${_scarceShadow[scarce]}',
        elementTips[scarce]!,
      ),
    ],
  );
}

const _scopeNouns = <FortuneScope, String>{
  FortuneScope.year: '해',
  FortuneScope.month: '달',
  FortuneScope.day: '날',
};

const fortuneLevelLabels = <int, String>{
  5: '아주 잘 맞는',
  4: '잘 맞는',
  3: '무난한',
  2: '천천히 가는',
};

/// 예: "결실의 날 · 정재".
String fortuneHeadline(Fortune f) =>
    '${godThemes[f.stemGod]!.keyword}의 ${_scopeNouns[f.scope]} · ${f.stemGod.label}';

/// 운 한 칸의 풀이 문장들.
List<String> fortuneLines(Fortune f, SajuChart c) {
  final dayBranch = c.pillars.day.branch;
  final b = f.ganji.branch;
  final noun = _scopeNouns[f.scope]!;
  return [
    godThemes[f.stemGod]!.text,
    if (f.helpful)
      '나에게 보탬이 되는 ${c.helpful.label}(${c.helpful.hanja})의 기운이 들어와 균형이 좋아지는 $noun이에요.',
    if (f.combine)
      '${b.hanja}가 내 일지 ${dayBranch.hanja}와 합을 이뤄, 사람과의 일이 부드럽게 풀리기 쉬워요.',
    if (f.clash)
      '${b.hanja}가 내 일지 ${dayBranch.hanja}와 마주 보는 자리라 변화와 이동이 생기기 쉬워요. '
          '서두르지 말고 한 박자 쉬어 가요.',
  ];
}

/// 대운 한 칸의 풀이.
String daeunLine(DaeunPeriod p) =>
    '${p.stemGod.label}·${p.branchGod.label}의 대운. ${godThemes[p.stemGod]!.text}';

const pillarMeanings = <PillarPos, String>{
  PillarPos.year: '조상 · 사회',
  PillarPos.month: '부모 · 직업',
  PillarPos.day: '나 · 배우자',
  PillarPos.hour: '자녀 · 말년',
};

String relationText(Relation r) {
  final where = r.at.map((p) => p.short).join(' · ');
  final e = r.element;
  return switch (r.kind) {
    RelationKind.stemCombine =>
      '$where의 천간이 손을 잡아요${e == null ? '' : '(${e.label}의 기운)'}. 사람·일과의 인연이 부드럽게 이어지는 힘이에요.',
    RelationKind.stemClash =>
      '$where의 천간이 마주 봐요. 서로 다른 생각이 부딪치며 결단과 변화를 만드는 힘이에요.',
    RelationKind.branchCombine => '$where의 지지가 짝을 이뤄요. 화합과 협력이 잘 되는 자리예요.',
    RelationKind.branchClash =>
      '$where의 지지가 마주 보며 움직임을 만들어요. 변화와 이동이 삶의 활력이 되는 자리예요.',
    RelationKind.trine =>
      '세 지지가 모여 ${e?.label ?? ''}(${e?.hanja ?? ''})의 큰 기운을 이뤄요. 뜻 맞는 무리와 함께할 때 일이 커져요.',
  };
}

const starTexts = <StarKind, String>{
  StarKind.cheoneul: '어려울 때 돕는 사람이 나타난다는 귀한 별이에요. 인복의 상징으로 봐요.',
  StarKind.munchang: '글과 배움, 표현의 재주를 뜻하는 별이에요.',
  StarKind.dohwa: '사람을 끄는 매력과 인기의 별이에요. 무대와 표현의 일에 잘 맞아요.',
  StarKind.yeokma: '이동과 변화, 넓은 활동 무대를 뜻하는 별이에요.',
  StarKind.hwagae: '예술과 학문, 사색의 별이에요. 혼자 깊이 파고드는 힘이 있어요.',
};

// ── 관상 × 사주 ───────────────────────────────────────────────────

/// 얼굴형의 오행.
Ohaeng faceElement(FaceType type) => switch (type) {
  FaceType.wood => Ohaeng.wood,
  FaceType.metal => Ohaeng.metal,
  FaceType.earth => Ohaeng.earth,
  FaceType.water => Ohaeng.water,
};

class FaceCombo {
  const FaceCombo(this.face, this.title, this.text);

  /// 얼굴형의 오행.
  final Ohaeng face;
  final String title;
  final String text;
}

/// 얼굴형의 오행과 사주(일간, 보완 오행)의 어울림.
FaceCombo faceCombo(FaceType type, SajuChart c) {
  final f = faceElement(type);
  final d = c.dayMaster.element;
  String e(Ohaeng x) => '${x.label}(${x.hanja})';
  if (f == c.helpful) {
    return FaceCombo(
      f,
      '얼굴이 사주를 채워 주는 상',
      '사주에 보탬이 되는 ${e(f)}의 기운을 얼굴형(${type.label})이 지니고 있어요. '
          '타고난 생김새가 사주의 균형을 거드는 조합으로 풀어요.',
    );
  }
  if (f == d) {
    return FaceCombo(
      f,
      '겉과 속이 같은 기운',
      '일간과 얼굴형이 같은 ${e(f)}의 기운이에요. '
          '타고난 성향이 얼굴에 그대로 드러나, 첫인상과 속마음이 한결같은 조합으로 풀어요.',
    );
  }
  if (f.generates == d) {
    return FaceCombo(
      f,
      '얼굴이 나를 북돋우는 상',
      '얼굴형의 ${e(f)} 기운이 일간의 ${e(d)} 기운을 낳아요(상생). '
          '사람들에게 주는 인상이 나에게 힘이 되어 돌아오는 조합으로 풀어요.',
    );
  }
  if (d.generates == f) {
    return FaceCombo(
      f,
      '속의 기운이 밖으로 피어나는 상',
      '일간의 ${e(d)} 기운이 얼굴형의 ${e(f)} 기운을 낳아요(상생). '
          '가진 재능이 표정과 인상으로 자연스레 드러나는 조합으로 풀어요.',
    );
  }
  if (f.controls == d) {
    return FaceCombo(
      f,
      '얼굴이 나를 다듬는 상',
      '얼굴형의 ${e(f)} 기운이 일간의 ${e(d)} 기운을 다듬어요. '
          '절제와 균형 감각이 인상에 배어 믿음을 주는 조합으로 풀어요.',
    );
  }
  return FaceCombo(
    f,
    '속의 기운이 겉을 이끄는 상',
    '일간의 ${e(d)} 기운이 얼굴형의 ${e(f)} 기운을 이끌어요. '
        '뜻한 바를 겉으로 밀고 나가는 주도력이 있는 조합으로 풀어요.',
  );
}
