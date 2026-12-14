import '../physiognomy/innate.dart' show FaceType;
import '../reading/templates.dart' show withJosa;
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

/// 세 가지 눈 앞에 두는 말.
const kLensIntro =
    '대가마다 사주를 보는 눈이 달라요. 힘의 균형을 보는 억부, 계절의 온도를 보는 조후, '
    '타고난 틀을 보는 격국이 대표예요. 같은 사주를 세 눈으로 보면 이래요.';

/// 두 가지 면 앞에 두는 말.
const kMasterViewIntro =
    '어느 눈으로 보든 옛 대가들의 당부는 같아요. 좋은 것은 낮춰 쓰고(抑), '
    '아쉬운 것은 채워 쓰라(扶)는 거예요.';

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

// ── 세 가지 눈: 억부 · 조후 · 격국 ───────────────────────────────
//
// 명리의 큰 갈래 셋이 같은 사주를 보는 법. 앞의 풀이는 억부로만 읽었으므로,
// "대가의 다른 관점"에서 조후와 격국의 눈을 나란히 보여 준다.

/// 사주를 보는 눈 하나.
class Lens {
  const Lens(this.name, this.hanja, this.looks, this.headline, this.text);

  final String name;
  final String hanja;

  /// 무엇을 보는 눈인가.
  final String looks;

  /// 이 사주에서 본 것 한 줄.
  final String headline;
  final String text;
}

String _el(Ohaeng e) => '${e.label}(${e.hanja})';

/// 한자를 괄호에 넣은 이름 뒤에, 읽는 소리의 받침에 맞는 조사를 붙인다.
/// [josa]는 받침 있을 때의 꼴: 이·은·을·으로·과.
String _named(String label, String hanja, String josa) {
  final tail = josa == '과'
      ? (withJosa(label, '은').endsWith('은') ? '과' : '와')
      : withJosa(label, josa).substring(label.length);
  return '$label($hanja)$tail';
}

const _gyeokTexts = <String, String>{
  '정관격': '규칙과 책임 속에서 신뢰를 쌓아 인정받는 틀이에요.',
  '편관격': '압박과 큰 과제를 돌파하며 단단해지는 틀이에요.',
  '정재격': '성실하게 쌓아 안정된 결실을 만드는 틀이에요.',
  '편재격': '넓게 움직이며 기회와 사람을 엮는 틀이에요.',
  '식신격': '재능을 꾸준히 펼쳐 먹고 누리는 복으로 잇는 틀이에요.',
  '상관격': '틀을 깨는 표현과 재주로 길을 여는 틀이에요.',
  '정인격': '배움과 인덕으로 든든한 뒷받침을 얻는 틀이에요.',
  '편인격': '남다른 탐구와 직관으로 자기 분야를 파고드는 틀이에요.',
  '건록격': '기댈 곳을 찾기보다 자기 힘으로 서서 일구는 틀이에요.',
  '양인격': '강한 추진력과 승부 근성으로 밀고 나가는 틀이에요.',
  '월겁격': '사람들 속에서 겨루고 어울리며 크는 틀이에요.',
  '비견격': '내 걸음을 지키며 뜻 맞는 사람과 나란히 가는 틀이에요.',
};

String _johuText(SajuChart c) {
  final j = c.johu;
  final need = j.need;
  if (need == null) {
    return '${j.season.label}에 태어나 춥지도 덥지도 않은 바탕이에요. '
        '조후의 눈으로는 따로 급한 기운이 없어요.';
  }
  final open = j.season == Season.winter
      ? '겨울에 태어나 바탕이 차가워요. 조후의 눈은 따뜻한 ${_el(need)}를 먼저 찾는데, '
      : '여름에 태어나 바탕이 뜨거워요. 조후의 눈은 식혀 주는 ${_el(need)}를 먼저 찾는데, ';
  return j.present
      ? '$open사주 안에 이미 그 기운이 있어요.'
      : '$open글자로는 드러나 있지 않아요. ${need.label}의 운이 올 때 한결 풀리고, '
            '평소에는 이렇게 채워요. ${elementTips[need]}';
}

String _gyeokHow(SajuChart c) {
  final g = c.gyeokguk;
  final month = c.pillars.month.branch;
  if (g.bySeat) {
    final dm = c.dayMaster;
    return '월지 ${_named(month.label, month.hanja, '은')} '
        '일간 ${dm.label}(${dm.hanja})의 ${c.stage(PillarPos.month)!.label} 자리라 이렇게 불러요.';
  }
  String who(String josa) =>
      '${g.stem.hanja}(${g.god.label})'
      '${withJosa(g.god.label, josa).substring(g.god.label.length)}';
  final at = '월지 ${month.label}(${month.hanja})';
  if (g.stem != month.main) {
    return '$at 속의 ${who('이')} 천간에 드러나 있어 이렇게 잡았어요.';
  }
  return g.revealed
      ? '$at의 본기 ${who('이')} 천간에도 드러나 있어 틀이 뚜렷해요.'
      : '$at의 본기 ${who('으로')} 잡았어요.';
}

/// 억부 · 조후 · 격국의 눈으로 본 이 사주.
List<Lens> lensesOf(SajuChart c) {
  final j = c.johu;
  final g = c.gyeokguk;
  return [
    Lens(
      '억부',
      '抑扶',
      '힘의 균형',
      '${c.strength.label}, 보탬은 ${_el(c.helpful)}',
      c.helpfulWhy,
    ),
    Lens(
      '조후',
      '調候',
      '계절의 온도',
      j.need == null
          ? '${j.season.label}에 태어난 온화한 바탕'
          : '${j.season.label}에 태어나 ${_el(j.need!)}가 반가움',
      _johuText(c),
    ),
    Lens('격국', '格局', '타고난 틀', g.name, '${_gyeokTexts[g.name]} ${_gyeokHow(c)}'),
  ];
}

/// 억부와 조후가 같은 곳을 보는지에 대한 한마디.
String lensVerdict(SajuChart c) {
  final need = c.johu.need;
  final helpful = c.helpful;
  if (need == null) {
    return '조후의 부담이 적은 계절이라, 억부가 가리키는 ${_el(helpful)}의 기운을 중심으로 보면 돼요.';
  }
  if (need == helpful) {
    return '억부와 조후가 모두 ${_el(helpful)}를 가리켜요. 두 눈이 같은 곳을 보니 이 기운의 쓰임이 뚜렷해요.';
  }
  if (c.johu.present) {
    return '조후가 찾는 ${_named(need.label, need.hanja, '은')} 이미 사주 안에 있어요. '
        '그러니 억부가 가리키는 ${_el(helpful)}의 기운을 채우는 데 마음을 쓰면 돼요.';
  }
  return '억부는 ${_el(helpful)}, 조후는 ${_el(need)}를 가리켜요. 대가마다 답이 갈리는 사주예요. '
      '힘의 균형이 급할 때는 ${helpful.label}의 기운을, 몸과 마음의 온도가 급할 때는 ${need.label}의 기운을 먼저 챙겨요.';
}

// ── 잘 맞는 배우자 (궁합) ────────────────────────────────────────
//
// 한 사람의 사주에서 "어떤 사람과 잘 맞는가"를 읽는다. 누구는 안 맞는다는 말은
// 하지 않는다. 성별에 따라 달리 보는 배우자성(재성·관성)은 쓰지 않고,
// 일지(배우자 자리)·보탬이 되는 기운·천간합·띠의 합만 본다. 상대의 생년월일은 받지 않는다.

class MatchPoint {
  const MatchPoint(this.glyph, this.title, this.text);

  /// 곁에 크게 보여 주는 한자.
  final String glyph;
  final String title;
  final String text;
}

const kMatchNote = '궁합은 잘 맞는 결을 보는 재미예요. 인연은 두 사람이 함께 만들어 가요.';

const _palaceTexts = <TenGod, String>{
  TenGod.bigyeon: '친구처럼 나란히 걷고 서로의 영역을 존중하는 사람과 잘 맞아요.',
  TenGod.geopjae: '활기 있고 승부도 즐겨서, 함께 있으면 자극이 되는 사람과 잘 맞아요.',
  TenGod.siksin: '같이 먹고 웃으며 일상을 즐길 줄 아는 편안한 사람과 잘 맞아요.',
  TenGod.sanggwan: '재치 있고 표현이 풍부해서 대화가 끊이지 않는 사람과 잘 맞아요.',
  TenGod.pyeonjae: '활동적이고 사교적이어서 함께 넓은 세상을 다니는 사람과 잘 맞아요.',
  TenGod.jeongjae: '성실하고 살뜰해서 생활을 함께 가꿔 가는 사람과 잘 맞아요.',
  TenGod.pyeongwan: '결단력과 추진력이 있어 믿고 기댈 수 있는 사람과 잘 맞아요.',
  TenGod.jeonggwan: '반듯하고 책임감 있어 약속을 지키는 사람과 잘 맞아요.',
  TenGod.pyeonin: '생각이 깊고 자기 세계가 있어, 서로의 혼자 있는 시간을 존중하는 사람과 잘 맞아요.',
  TenGod.jeongin: '따뜻하게 챙겨 주고 기대어 쉴 수 있는 사람과 잘 맞아요.',
};

const _personTraits = <Ohaeng, String>{
  Ohaeng.wood: '곧고 자라려는 마음이 큰',
  Ohaeng.fire: '밝고 표현이 시원한',
  Ohaeng.earth: '듬직하고 품이 넓은',
  Ohaeng.metal: '맺고 끊음이 분명하고 의리 있는',
  Ohaeng.water: '유연하고 지혜로운',
};

/// 어떤 배우자가 잘 맞는가: 네 가지 눈.
List<MatchPoint> matchPoints(SajuChart c) {
  final dm = c.dayMaster;
  final seat = c.pillars.day.branch;
  final seatGod = tenGodOf(dm, seat.main);
  final helpful = c.helpful;
  final helpfulStems = [
    for (final s in Stem.values)
      if (s.element == helpful) s.hanja,
  ].join('·');
  final partner = Stem.values[(dm.index + 5) % 10];
  final year = c.pillars.year.branch;
  final trine = [
    for (final b in Branch.values)
      if (b != year && trineOf(b) == trineOf(year)) '${b.animal}띠',
  ].join('·');
  final six = Branch.values[(13 - year.index) % 12];
  return [
    MatchPoint(
      seat.hanja,
      '배우자 자리, ${seatGod.label}',
      '일지 ${_named(seat.label, seat.hanja, '은')} 배우자가 앉는 자리로 봐요. '
          '${_palaceTexts[seatGod]}',
    ),
    MatchPoint(
      helpful.hanja,
      '나를 채워 주는 사람',
      '${_el(helpful)}의 기운이 넉넉한 사람이 내게 모자란 것을 채워 줘요. '
          '${_personTraits[helpful]} 사람, 일간이 $helpfulStems인 사람이에요.',
    ),
    MatchPoint(
      partner.hanja,
      '일간끼리의 합',
      '내 일간 ${_named(dm.label, dm.hanja, '과')} '
          '${_named(partner.label, partner.hanja, '은')} 천간합이에요. '
          '일간이 ${partner.label}(${partner.hanja})인 사람과는 처음부터 끌리는 조합으로 봐요.',
    ),
    MatchPoint(
      year.hanja,
      '띠의 어울림',
      '${year.animal}띠(입춘 기준)인 나는 $trine와 삼합, ${six.animal}띠와 육합이라 어울림이 좋다고 봐요.',
    ),
  ];
}

// ── 나의 낙(樂) ──────────────────────────────────────────────────
//
// 일간이 낳는 기운(식상)은 먹고 즐기고 표현하는 재주로 본다.
// 그 오행으로 "무엇을 할 때 즐거운 사람인가"를, 오늘의 십성으로 "오늘의 낙"을 고른다.

const _joyRoots = <Ohaeng, String>{
  Ohaeng.wood: '새로 배우고 키워 가는 데서 낙이 나와요. 식물 가꾸기, 공부, 새 취미의 첫걸음 같은 것들이에요.',
  Ohaeng.fire: '표현하고 사람들과 어울리는 데서 낙이 나와요. 이야기 나누기, 모임, 꾸미는 일 같은 것들이에요.',
  Ohaeng.earth: '챙기고 가꾸는 데서 낙이 나와요. 요리, 집 가꾸기, 누군가를 돌보는 일 같은 것들이에요.',
  Ohaeng.metal: '만들고 다듬어 완성하는 데서 낙이 나와요. 손으로 만들기, 정리, 악기 같은 것들이에요.',
  Ohaeng.water: '생각을 흘려보내고 훌쩍 떠나는 데서 낙이 나와요. 글쓰기, 여행, 물가 산책 같은 것들이에요.',
};

/// 일간이 낳는 오행: 낙의 뿌리.
Ohaeng joyElement(SajuChart c) => c.dayMaster.element.generates;

/// 무엇을 할 때 즐거운 사람인가.
String joyRoot(SajuChart c) {
  final mine = c.dayMaster.element;
  final out = joyElement(c);
  return '${_el(mine)}인 나는 ${_named(out.label, out.hanja, '을')} 낳아요. '
      '내가 낳는 기운(식상)이 곧 즐기는 재주예요. '
      '${_joyRoots[out]}';
}

/// 낙의 기운이 사주에 얼마나 드러나 있는가.
String joyAmount(SajuChart c) {
  final share = c.groups[TenGodGroup.output]!.round();
  if (share == 0) {
    return '사주에 식상이 글자로 드러나 있지 않아요. 낙이 저절로 찾아오기보다, 일부러 시간을 내어 즐길 때 채워지는 사람이에요.';
  }
  if (share >= 25) {
    return '식상의 비중이 넉넉해요($share%). 즐길 줄 아는 재주를 타고났으니 낙을 미루지만 않으면 돼요.';
  }
  return '식상의 비중은 $share%예요. 바쁠수록 낙을 일정에 먼저 적어 두면 좋아요.';
}

const _dailyJoys = <TenGodGroup, List<String>>{
  TenGodGroup.self: [
    '친한 사람에게 먼저 연락해 밥 약속 잡기',
    '내 속도로 30분 걷기',
    '운동으로 땀 한 번 내기',
    '오래된 사진첩 꺼내 보기',
  ],
  TenGodGroup.output: [
    '먹고 싶던 것 한 가지 제대로 먹기',
    '좋아하는 노래 크게 따라 부르기',
    '끄적끄적 그리거나 써 보기',
    '새 요리 하나 해 보기',
  ],
  TenGodGroup.wealth: [
    '작은 것 하나 나에게 선물하기',
    '서랍 한 칸 정리하고 뿌듯해하기',
    '가 보고 싶던 가게 들르기',
    '모아 둔 것을 세어 보고 작은 목표 하나 세우기',
  ],
  TenGodGroup.officer: [
    '미뤄 둔 일 하나 끝내고 후련해하기',
    '평소보다 한 단계 단정하게 차려입고 나서기',
    '약속에 10분 일찍 가서 여유 누리기',
    '할 일 목록에 줄 하나 시원하게 긋기',
  ],
  TenGodGroup.resource: [
    '읽고 싶던 책 열 쪽 읽기',
    '따뜻한 차 한 잔 천천히 마시기',
    '낮잠 20분',
    '배우고 싶던 것 영상 하나 보기',
  ],
};

/// 오늘의 낙: 오늘의 십성 갈래에 맞는 작은 즐거움 하나. 날마다 바뀐다.
String joyOfDay(Fortune today, DateTime now) {
  final list = _dailyJoys[today.stemGod.group]!;
  final day =
      DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
  return list[day % list.length];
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
