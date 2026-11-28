import '../../core/reading.dart';
import '../../core/stats.dart';
import '../reading/rules.dart';

// 타고난 관상 (설계서 1.1절 첫째 층, 2.4절 골상 지표).
//
// 형태 지표(두 눈 사이 거리 대비 비율)를 기준값과 견줘 전통 해석으로 푼다.
// - 고정된 생김새는 긍정·중립으로만 푼다. 부정적인 성격 판정은 하지 않는다.
// - 측정이 여러 번이면 날짜별 중앙값의 중앙값을 쓴다. 한 번의 자세·표정에 흔들리지 않게.
// - 기준값([RuleParams.traitPriors])은 초기 추정이다. 여러 사람의 측정이 모이면 그 분포로 바꾼다.
// - 이마 높이(상정)와 화형(火形)은 헤어라인·이마 폭을 재지 못해 아직 판정하지 않는다.

enum TraitLevel { low, mid, high }

/// 측정이 얼마나 안정적인지 (Phase 0 반복성 측정 결과에 따른 분류).
enum TraitStability {
  /// 측정 간 변동이 작다.
  stable('안정'),

  /// 자세·표정에 따라 흔들릴 수 있다: 여러 번 잰 뒤의 값을 참고로 본다.
  tentative('참고');

  const TraitStability(this.label);
  final String label;
}

class TraitDef {
  const TraitDef({
    required this.id,
    required this.title,
    required this.source,
    required this.stability,
    required this.labels,
    required this.texts,
  });

  /// [RuleParams.traitPriors]의 키.
  final String id;
  final String title;

  /// 전통 관상의 어느 갈래에서 온 해석인지.
  final String source;
  final TraitStability stability;

  /// [low, mid, high]의 짧은 이름.
  final List<String> labels;

  /// [low, mid, high]의 풀이.
  final List<String> texts;
}

const traitDefs = <TraitDef>[
  TraitDef(
    id: 'samjeong',
    title: '삼정 (중정과 하정)',
    source: '삼정론',
    stability: TraitStability.tentative,
    labels: ['하정이 긴 편', '고른 편', '중정이 긴 편'],
    texts: [
      '코끝에서 턱까지(하정)가 긴 편이에요. 하정은 말년운의 자리로, 나이 들수록 기반이 든든해지는 상으로 풉니다.',
      '중정과 하정이 고른 편이에요. 중년과 말년의 운이 고르게 이어지는 상으로 풉니다.',
      '눈높이에서 코끝까지(중정)가 긴 편이에요. 중정은 중년운의 자리로, 중년에 자기 힘으로 일을 이루는 상으로 풉니다.',
    ],
  ),
  TraitDef(
    id: 'browGap',
    title: '명궁 (미간)',
    source: '12궁 · 명궁',
    stability: TraitStability.stable,
    labels: ['좁은 편', '알맞은 편', '넓은 편'],
    texts: [
      '미간이 좁은 편이에요. 한 가지에 깊이 몰입하는 집중력과 꼼꼼함이 강점인 상으로 풉니다.',
      '미간 폭이 알맞아요. 뜻을 세우고 밀고 나가는 힘이 고른 상으로 봅니다.',
      '미간이 넓은 편이에요. 명궁이 넓으면 도량이 넓고 일이 막힘없이 풀리는 상으로 봅니다.',
    ],
  ),
  TraitDef(
    id: 'browH',
    title: '전택궁 (눈과 눈썹 사이)',
    source: '12궁 · 전택궁',
    stability: TraitStability.tentative,
    labels: ['가까운 편', '알맞은 편', '넓은 편'],
    texts: [
      '눈과 눈썹 사이가 가까운 편이에요. 판단과 실행이 빠르고 목표에 곧장 다가서는 상으로 풉니다.',
      '전택궁이 알맞은 넓이예요. 여유와 실행력이 균형을 이룬 상으로 봅니다.',
      '눈과 눈썹 사이가 넓은 편이에요. 너그럽고 여유가 있으며 집안과 터전의 복이 있는 상으로 봅니다.',
    ],
  ),
  TraitDef(
    id: 'eye',
    title: '눈 (감찰관)',
    source: '오관 · 감찰관',
    stability: TraitStability.tentative,
    labels: ['가늘고 긴 편', '균형 잡힌 편', '크고 또렷한 편'],
    texts: [
      '눈이 가늘고 긴 편이에요. 관찰력이 좋고 속을 쉽게 드러내지 않는 신중한 상으로 봅니다.',
      '눈매가 균형 잡혀 있어요. 감성과 신중함이 고루 있는 상으로 봅니다.',
      '눈이 크고 또렷한 편이에요. 감수성과 표현력이 풍부하고 사람의 마음을 잘 읽는 상으로 봅니다.',
    ],
  ),
  TraitDef(
    id: 'noseW',
    title: '콧방울 (재백궁)',
    source: '12궁 · 재백궁',
    stability: TraitStability.stable,
    labels: ['아담한 편', '알맞은 편', '넓은 편'],
    texts: [
      '콧방울이 아담한 편이에요. 재물을 쌓아 두기보다 굴리고 쓰는 데 밝은 상으로 풉니다.',
      '콧방울이 알맞아요. 벌고 쓰는 균형이 좋은 상으로 봅니다.',
      '콧방울이 넓고 든든한 편이에요. 콧방울은 재물 창고로 보아, 모은 것을 지키는 힘이 좋은 상으로 봅니다.',
    ],
  ),
  TraitDef(
    id: 'mouthW',
    title: '입 (출납관)',
    source: '오관 · 출납관',
    stability: TraitStability.stable,
    labels: ['작은 편', '알맞은 편', '큰 편'],
    texts: [
      '입이 작은 편이에요. 말과 씀씀이에 신중하고 섬세하게 챙기는 상으로 봅니다.',
      '입 크기가 알맞아요. 말과 행동의 균형이 좋은 상으로 봅니다.',
      '입이 큰 편이에요. 활동 범위가 넓고 대범하며 먹을 복이 있는 상으로 봅니다.',
    ],
  ),
  TraitDef(
    id: 'jaw',
    title: '턱 (지각)',
    source: '삼정 · 하정',
    stability: TraitStability.stable,
    labels: ['갸름한 편', '균형 잡힌 편', '넓은 편'],
    texts: [
      '턱선이 갸름한 편이에요. 감각이 예민하고 움직임이 가벼워 새로운 일에 빠른 상으로 풉니다.',
      '턱선이 균형 잡혀 있어요. 끈기와 민첩함이 고루 있는 상으로 봅니다.',
      '턱이 넓고 든든한 편이에요. 뒷심이 좋고 말년 기반이 안정되며 따르는 사람이 많은 상으로 봅니다.',
    ],
  ),
];

/// 얼굴형 오행 (설계서 2.4절). 화형은 이마 폭을 재게 되면 더한다.
enum FaceType {
  wood('목형', '木', '길고 갸름한 얼굴',
      '곧게 뻗는 나무의 기운이에요. 어질고(仁) 배움과 성장을 귀하게 여기는 상으로 봅니다.'),
  metal('금형', '金', '각이 지고 반듯한 얼굴',
      '단단한 쇠의 기운이에요. 의리(義)를 중히 여기고 결단과 원칙이 분명한 상으로 봅니다.'),
  earth('토형', '土', '넓고 두터운 얼굴',
      '너른 땅의 기운이에요. 믿음(信)과 끈기가 있고 맡은 것을 지켜 내는 상으로 봅니다.'),
  water('수형', '水', '둥글고 부드러운 얼굴',
      '흐르는 물의 기운이에요. 지혜(智)롭고 유연하며 사람을 잘 사귀는 상으로 봅니다.');

  const FaceType(this.label, this.hanja, this.shape, this.text);
  final String label;
  final String hanja;
  final String shape;
  final String text;
}

class TraitResult {
  const TraitResult({
    required this.def,
    required this.value,
    required this.z,
    required this.level,
  });

  final TraitDef def;

  /// 측정값 (두 눈 사이 거리 대비 비율, 또는 비율끼리의 비).
  final double value;

  /// 기준값 대비 표준화 값.
  final double z;
  final TraitLevel level;

  String get label => def.labels[level.index];
  String get text => def.texts[level.index];
}

class InnateReading {
  const InnateReading({
    required this.readings,
    required this.days,
    required this.traits,
    required this.values,
    required this.ruleVersion,
    required this.paramsVersion,
    this.faceType,
    this.secondary,
    this.balanced = false,
    this.faceScores = const {},
  });

  /// 풀이에 쓴 측정 수와 날 수.
  final int readings;
  final int days;

  /// 가장 가까운 얼굴형과, 점수가 가까운 보조형.
  final FaceType? faceType;
  final FaceType? secondary;

  /// 어느 형으로도 뚜렷이 치우치지 않았다.
  final bool balanced;
  final Map<FaceType, double> faceScores;
  final List<TraitResult> traits;

  /// 계산에 쓴 값 (기준값 보정용으로 화면에 보여 준다).
  final Map<String, double> values;
  final String ruleVersion;
  final String paramsVersion;

  bool get isEmpty => faceType == null && traits.isEmpty;
}

const _shapeKeys = <String>[
  'shape.faceW_cheek',
  'shape.faceW_mouth',
  'shape.faceLen',
  'shape.noseLen',
  'shape.noseW',
  'shape.mouthW',
  'shape.browGap',
  'shape.browH',
  'shape.earL',
  'shape.earR',
];

/// 풀이에 쓰는 비율을 형태 지표에서 만든다. 재료가 없으면 그 항목은 빠진다.
Map<String, double> traitValues(Map<String, double> shape) {
  final cheek = shape['shape.faceW_cheek'];
  final mouthLevel = shape['shape.faceW_mouth'];
  final len = shape['shape.faceLen'];
  final noseLen = shape['shape.noseLen'];
  final earL = shape['shape.earL'];
  final earR = shape['shape.earR'];
  final eyes = <double>[?earL, ?earR];
  final out = <String, double>{};
  void put(String k, double? v) {
    if (v != null && v.isFinite) out[k] = v;
  }

  if (cheek != null && len != null && len > 0) put('wl', cheek / len);
  if (cheek != null && mouthLevel != null && cheek > 0) {
    put('jaw', mouthLevel / cheek);
  }
  if (noseLen != null && len != null && len - noseLen > 0) {
    put('samjeong', noseLen / (len - noseLen));
  }
  put('browGap', shape['shape.browGap']);
  put('browH', shape['shape.browH']);
  if (eyes.isNotEmpty) put('eye', mean(eyes));
  put('noseW', shape['shape.noseW']);
  put('mouthW', shape['shape.mouthW']);
  return out;
}

/// 측정 기록에서 타고난 관상을 푼다. 가장 최근 엔진 버전의 측정만 쓴다.
InnateReading computeInnate(
  List<Reading> readings, {
  RuleParams params = RuleParams.defaults,
}) {
  final ok = readings.where((r) => r.quality >= params.minQuality).toList()
    ..sort((a, b) => a.takenAt.compareTo(b.takenAt));
  final used = ok.isEmpty
      ? const <Reading>[]
      : ok.where((r) => r.engineVersion == ok.last.engineVersion).toList();

  // 날짜별 중앙값 → 그 중앙값
  final byDay = <String, List<Reading>>{};
  for (final r in used) {
    byDay.putIfAbsent(r.dayKey, () => []).add(r);
  }
  final shape = <String, double>{};
  for (final k in _shapeKeys) {
    final daily = <double>[
      for (final rs in byDay.values)
        if (rs.any((r) => r.metrics.containsKey(k)))
          median([for (final r in rs) ?r.metrics[k]]),
    ];
    if (daily.isNotEmpty) shape[k] = median(daily);
  }
  final values = traitValues(shape);

  double? zOf(String id) {
    final v = values[id];
    final prior = params.traitPriors[id];
    if (v == null || prior == null || prior.length != 2 || prior[1] <= 0) {
      return null;
    }
    return (v - prior[0]) / prior[1];
  }

  final traits = <TraitResult>[];
  for (final def in traitDefs) {
    final z = zOf(def.id);
    if (z == null) continue;
    final level = z > params.traitBand
        ? TraitLevel.high
        : (z < -params.traitBand ? TraitLevel.low : TraitLevel.mid);
    traits.add(
        TraitResult(def: def, value: values[def.id]!, z: z, level: level));
  }

  // 얼굴형: 폭÷길이(wl)와 턱 폭÷광대 폭(jaw)으로 가장 가까운 형을 고른다.
  FaceType? faceType;
  FaceType? secondary;
  var balanced = false;
  final scores = <FaceType, double>{};
  final zw = zOf('wl');
  final zj = zOf('jaw');
  if (zw != null && zj != null) {
    scores[FaceType.wood] = -zw; // 길고 갸름하다
    scores[FaceType.metal] = zj - 0.5 * zw.abs(); // 턱이 넓고 길이는 보통
    scores[FaceType.earth] = zw < zj ? zw : zj; // 폭도 턱도 넓다
    scores[FaceType.water] = zw - 0.5 * zj; // 폭이 넓고 턱은 둥글다
    final ranked = scores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    faceType = ranked[0].key;
    balanced = ranked[0].value < 0.4;
    if (ranked[0].value - ranked[1].value < 0.5) secondary = ranked[1].key;
  }

  return InnateReading(
    readings: used.length,
    days: byDay.length,
    faceType: faceType,
    secondary: secondary,
    balanced: balanced,
    faceScores: scores,
    traits: traits,
    values: values,
    ruleVersion: kRuleVersion,
    paramsVersion: params.version,
  );
}
