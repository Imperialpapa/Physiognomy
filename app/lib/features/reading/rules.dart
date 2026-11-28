// 전통 규칙 세트 (설계서 2.1·2.2·6.1절).
//
// 두 부분으로 나눈다 (설계서 10.4절: 학습 루프).
// - 규칙의 의미(궁과 부위, 오색의 뜻, 분야 연결): 전통을 따르며 고정한다.
//   바꾸면 [kRuleVersion]을 올린다.
// - 숫자([RuleParams]: 임계값, 가중치, 기본 산포, 형태 기준값): 초기값이며,
//   쌓인 데이터로 조정하는 대상이다. 조정하면 [RuleParams.version]을 올린다.
// 풀이마다 두 버전을 함께 기록해, 어떤 규칙과 숫자가 그 풀이를 냈는지 추적한다.

/// 규칙의 의미나 문장 틀이 바뀌면 올린다.
///
/// r0.2 (2026-11-28): 흐름 문장의 "전체 기색"을 "주요 부위의 기색"으로 고침 (실제로 궁별
/// 상대 밝기를 모은 값이라서). 얼굴 전체의 색 변화를 풀이 기록에 남기기 시작함 (판정에는
/// 쓰지 않음). 판정 방식은 r0.1과 같다.
const String kRuleVersion = 'r0.2';

/// 오색 판정 (설계서 2.2절).
enum GiColor {
  hwangmyeong('황명'),
  hong('홍'),
  pyeong('평'),
  baek('백'),
  cheong('청'),
  jeok('적'),
  am('암');

  const GiColor(this.label);
  final String label;

  static GiColor fromName(String name) => GiColor.values
      .firstWhere((c) => c.name == name, orElse: () => GiColor.pyeong);
}

/// 운 분야 (설계서 6.1절).
enum Domain {
  wealth('재물'),
  career('직장'),
  love('연애'),
  health('건강'),
  social('대인');

  const Domain(this.label);
  final String label;

  static Domain? fromName(String name) {
    for (final d in Domain.values) {
      if (d.name == name) return d;
    }
    return null;
  }
}

/// 기색을 읽는 자리. 12궁과, 12궁 밖이지만 함께 보는 관골·지각.
class PalaceDef {
  const PalaceDef(this.id, this.name, this.zoneLabel, this.zones, this.field);

  final String id;

  /// 궁 이름.
  final String name;

  /// 얼굴 부위 이름 (문장에 쓴다).
  final String zoneLabel;

  /// 측정 부위 id (zones.dart). 좌우가 있으면 평균한다.
  final List<String> zones;

  /// 전통에서 이 자리가 맡는 분야 (문장에 쓴다).
  final String field;
}

const palaceDefs = <PalaceDef>[
  PalaceDef('myeong', '명궁', '인당', ['indang'], '전체 운과 의지'),
  PalaceDef('gwanrok', '관록궁', '이마 가운데', ['forehead'], '일과 명예'),
  PalaceDef('bokdeok', '복덕궁', '이마 양쪽', ['foreheadL', 'foreheadR'], '복과 마음의 안정'),
  PalaceDef('jilaek', '질액궁', '산근', ['sangeun'], '몸의 컨디션'),
  PalaceDef('jaebaek', '재백궁', '코끝', ['nose'], '재물'),
  PalaceDef('namnyeo', '남녀궁', '눈 밑', ['undereyeL', 'undereyeR'], '활력'),
  PalaceDef('gwangol', '관골', '광대', ['cheekL', 'cheekR'], '사회적 힘'),
  PalaceDef('cheocheop', '처첩궁', '눈꼬리 옆', ['eyetailL', 'eyetailR'], '연애와 인연'),
  PalaceDef('jigak', '지각', '턱', ['chin'], '기반과 뒷심'),
  PalaceDef('nobok', '노복궁', '턱 양옆', ['jawL', 'jawR'], '아랫사람과 인간관계'),
];

PalaceDef? palaceById(String id) {
  for (final p in palaceDefs) {
    if (p.id == id) return p;
  }
  return null;
}

/// 궁마다 보는 색 통계. dL·da·db는 부위 값에서 얼굴 전체 값을 뺀 상대 지표다
/// (설계서 4.3절: 전체 조명 변화에 강하다). unif는 부위 안 밝기의 고르기.
const kColorStats = <String>['dL', 'da', 'db', 'unif'];

/// 조정 가능한 숫자. 모두 초기값이다.
class RuleParams {
  const RuleParams({
    this.version = 'p0.1',
    this.bright = 0.5,
    this.red = 0.8,
    this.dim = 0.5,
    this.pale = 0.8,
    this.blue = 0.5,
    this.dark = 1.0,
    this.unifWorse = 0.5,
    this.noise = 0.5,
    this.colorScores = const {
      'hwangmyeong': 2,
      'hong': 1,
      'pyeong': 0,
      'baek': -1,
      'cheong': -1,
      'jeok': -1,
      'am': -2,
    },
    this.palaceWeights = const {
      'myeong': 0.25,
      'jaebaek': 0.15,
      'namnyeo': 0.15,
      'jilaek': 0.10,
      'gwanrok': 0.10,
      'bokdeok': 0.05,
      'gwangol': 0.05,
      'cheocheop': 0.05,
      'jigak': 0.05,
      'nobok': 0.05,
    },
    this.domainWeights = const {
      'wealth': {'jaebaek': 1},
      'career': {'gwanrok': 0.5, 'myeong': 0.5},
      'love': {'cheocheop': 1},
      'health': {'jilaek': 0.5, 'namnyeo': 0.5},
      'social': {'nobok': 1},
    },
    this.priorSigma = const {'dL': 1.0, 'da': 0.6, 'db': 0.6, 'unif': 0.4},
    this.sigmaFloor = const {'dL': 0.4, 'da': 0.25, 'db': 0.25, 'unif': 0.15},
    this.priorStrength = 5,
    this.baselineWindow = 10,
    this.maturityDays = 7,
    this.minQuality = 0.6,
    this.maxBaselineAgeDays = 90,
    this.traitPriors = const {
      'wl': [1.26, 0.07],
      'jaw': [0.84, 0.04],
      'samjeong': [0.53, 0.06],
      'browGap': [0.42, 0.06],
      'browH': [0.40, 0.05],
      'eye': [0.30, 0.04],
      'noseW': [0.52, 0.05],
      'mouthW': [0.80, 0.06],
    },
    this.traitBand = 0.8,
  });

  static const defaults = RuleParams();

  /// 숫자 묶음의 버전.
  final String version;

  // ── 오색 판정 임계값 (z 단위, 설계서 2.2절) ────────────────────────
  /// 황명: 밝기 z가 이보다 크다.
  final double bright;

  /// 홍·적: 붉음 z가 이보다 크다.
  final double red;

  /// 적·청: 밝기 z가 −이 값보다 작다. 홍은 밝기가 이 선 위에서 유지돼야 한다.
  final double dim;

  /// 백: 밝기 z가 이보다 크고 붉음 z가 −이 값보다 작다.
  final double pale;

  /// 청: 노랑/파랑 z가 −이 값보다 작다.
  final double blue;

  /// 암: 밝기 z가 −이 값보다 작다.
  final double dark;

  /// 황명: 고르기 z가 이보다 나빠지지 않아야 한다 (unif는 클수록 얼룩짐).
  final double unifWorse;

  /// 흐름 판정에서 "변화 없음"으로 보는 |z| (설계서 5.1절).
  final double noise;

  // ── 점수와 가중치 (설계서 6.1절) ─────────────────────────────────
  final Map<String, double> colorScores;
  final Map<String, double> palaceWeights;

  /// 분야 → (궁 → 가중치). 개인화 학습이 가장 먼저 조정할 대상이다.
  final Map<String, Map<String, double>> domainWeights;

  // ── 기준선 (설계서 5.1절) ───────────────────────────────────────
  /// 통계별 일간 산포의 기본값. 개인 기록이 쌓이면 그쪽으로 옮겨 간다.
  final Map<String, double> priorSigma;

  /// 산포 하한 (측정 잡음보다 작아지지 않게).
  final Map<String, double> sigmaFloor;

  /// 기본 산포를 개인 기록 몇 일치로 칠지 (설계서 3.2절의 k).
  final double priorStrength;
  final int baselineWindow;

  /// 기준선이 다 찼다고 보는 일수.
  final int maturityDays;
  final double minQuality;
  final int maxBaselineAgeDays;

  // ── 타고난 관상 (설계서 2.4절) ───────────────────────────────────
  /// 형태 지표의 기준값 [중심, 폭]. 여러 사람의 측정이 모이면 그 분포로 바꾼다.
  final Map<String, List<double>> traitPriors;

  /// |z|가 이보다 작으면 "알맞은 편".
  final double traitBand;

  double scoreOf(GiColor c) => colorScores[c.name] ?? 0;

  Map<String, Object?> toJson() => {
        'version': version,
        'bright': bright,
        'red': red,
        'dim': dim,
        'pale': pale,
        'blue': blue,
        'dark': dark,
        'unifWorse': unifWorse,
        'noise': noise,
        'colorScores': colorScores,
        'palaceWeights': palaceWeights,
        'domainWeights': domainWeights,
        'priorSigma': priorSigma,
        'sigmaFloor': sigmaFloor,
        'priorStrength': priorStrength,
        'baselineWindow': baselineWindow,
        'maturityDays': maturityDays,
        'minQuality': minQuality,
        'maxBaselineAgeDays': maxBaselineAgeDays,
        'traitPriors': traitPriors,
        'traitBand': traitBand,
      };

  /// 빠진 항목은 기본값으로 채운다. 묶음(맵)도 적힌 키만 바꾸고 나머지는 기본값을
  /// 유지한다: 학습으로 고친 숫자 몇 개만 적은 파일을 그대로 쓸 수 있어야 한다.
  /// 분야 가중치는 분야 단위로 바꾼다 (그 분야에 쓸 궁의 구성이 통째로 바뀐다).
  factory RuleParams.fromJson(Map<String, dynamic> j) {
    const d = RuleParams.defaults;
    double dbl(String k, double fallback) =>
        (j[k] as num?)?.toDouble() ?? fallback;
    int integer(String k, int fallback) => (j[k] as num?)?.toInt() ?? fallback;
    Map<String, double> dmap(String k, Map<String, double> fallback) {
      final m = _doubleMap(j[k]);
      return m.isEmpty ? fallback : {...fallback, ...m};
    }

    final dw = <String, Map<String, double>>{
      if (j['domainWeights'] is Map)
        for (final e in (j['domainWeights'] as Map).entries)
          if (_doubleMap(e.value).isNotEmpty)
            e.key as String: _doubleMap(e.value),
    };
    final tp = <String, List<double>>{
      if (j['traitPriors'] is Map)
        for (final e in (j['traitPriors'] as Map).entries)
          if (e.value is List &&
              (e.value as List).length == 2 &&
              (e.value as List).every((v) => v is num))
            e.key as String: [
              for (final v in e.value as List) (v as num).toDouble(),
            ],
    };
    return RuleParams(
      version: j['version'] as String? ?? d.version,
      bright: dbl('bright', d.bright),
      red: dbl('red', d.red),
      dim: dbl('dim', d.dim),
      pale: dbl('pale', d.pale),
      blue: dbl('blue', d.blue),
      dark: dbl('dark', d.dark),
      unifWorse: dbl('unifWorse', d.unifWorse),
      noise: dbl('noise', d.noise),
      colorScores: dmap('colorScores', d.colorScores),
      palaceWeights: dmap('palaceWeights', d.palaceWeights),
      domainWeights: dw.isEmpty ? d.domainWeights : {...d.domainWeights, ...dw},
      priorSigma: dmap('priorSigma', d.priorSigma),
      sigmaFloor: dmap('sigmaFloor', d.sigmaFloor),
      priorStrength: dbl('priorStrength', d.priorStrength),
      baselineWindow: integer('baselineWindow', d.baselineWindow),
      maturityDays: integer('maturityDays', d.maturityDays),
      minQuality: dbl('minQuality', d.minQuality),
      maxBaselineAgeDays: integer('maxBaselineAgeDays', d.maxBaselineAgeDays),
      traitPriors: tp.isEmpty ? d.traitPriors : {...d.traitPriors, ...tp},
      traitBand: dbl('traitBand', d.traitBand),
    );
  }
}

Map<String, double> _doubleMap(Object? o) => {
      if (o is Map)
        for (final e in o.entries)
          if (e.key is String && e.value is num)
            e.key as String: (e.value as num).toDouble(),
    };

/// 오색 판정 (설계서 2.2절). z는 본인 기준선 대비 변화량이다.
///
/// 순서가 뜻을 가진다: 붉음이 뚜렷하면 밝기에 따라 적·홍으로 먼저 가르고,
/// 그다음 백 → 청 → 암 → 황명을 본다. 어느 것도 아니면 평.
GiColor judgeColor({
  required double zL,
  required double za,
  required double zb,
  double zUnif = 0,
  RuleParams params = RuleParams.defaults,
}) {
  if (!zL.isFinite) return GiColor.pyeong;
  final a = za.isFinite ? za : 0.0;
  final b = zb.isFinite ? zb : 0.0;
  final u = zUnif.isFinite ? zUnif : 0.0;
  if (a > params.red) {
    return zL < -params.dim ? GiColor.jeok : GiColor.hong;
  }
  if (zL > params.pale && a < -params.pale) return GiColor.baek;
  if (zL < -params.dim && b < -params.blue) return GiColor.cheong;
  if (zL < -params.dark) return GiColor.am;
  if (zL > params.bright && u <= params.unifWorse) return GiColor.hwangmyeong;
  return GiColor.pyeong;
}

/// 분야 점수(−2~+2)를 별 1~5개로.
int levelOf(double score) {
  if (score <= -1.5) return 1;
  if (score <= -0.5) return 2;
  if (score < 0.5) return 3;
  if (score < 1.5) return 4;
  return 5;
}

/// 두드러진 부정 기색을 누르는 오행의 색 (설계서 6.1절: 오행 상극).
const luckyColorFor = <GiColor, String>{
  GiColor.cheong: '흰색',
  GiColor.jeok: '남색·검정',
  GiColor.baek: '붉은색',
  GiColor.am: '노란색',
};
