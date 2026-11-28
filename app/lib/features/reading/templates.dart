import '../timeline/slot_clock.dart';
import 'baseline.dart';
import 'interpretation.dart';
import 'rules.dart';

// 템플릿 문장 (설계서 6.2절의 "템플릿" 경로, 6.3절 콘텐츠 원칙).
//
// - 단정하지 않는다: "~하는 흐름", "~해 보세요".
// - 부정적 기색은 반드시 회복 방법과 함께 전한다.
// - 같은 날 같은 시간대에는 같은 문장 틀을 고른다 (다시 재도 문장이 바뀌지 않게).
// - 어떤 틀을 보여 줬는지 번호를 돌려준다 (학습 때 "사용자가 본 것"의 기록).

/// 모든 풀이 화면 아래에 붙이는 고지 (설계서 6.3절).
const String kDisclaimer =
    '오락을 위한 풀이예요. 중요한 결정은 운세에 맡기지 마세요. 얼굴은 사는 대로 바뀝니다.';

/// 받침에 맞춰 조사를 붙인다. [josa]는 받침 있을 때의 꼴: 이·은·을·으로.
String withJosa(String word, String josa) {
  final b = _batchim(word);
  final hasBatchim = b > 0;
  return word +
      switch (josa) {
        '이' => hasBatchim ? '이' : '가',
        '은' => hasBatchim ? '은' : '는',
        '을' => hasBatchim ? '을' : '를',
        '으로' => (hasBatchim && b != 8) ? '으로' : '로', // ㄹ 받침은 '로'
        _ => josa,
      };
}

/// 마지막 글자의 받침 번호 (없으면 0, 한글이 아니면 0).
int _batchim(String word) {
  if (word.isEmpty) return 0;
  final c = word.codeUnitAt(word.length - 1);
  if (c < 0xAC00 || c > 0xD7A3) return 0;
  return (c - 0xAC00) % 28;
}

final _token = RegExp(r'\{(zone|field)(?::([^}]+))?\}');

/// `{zone}`, `{zone:이}`, `{field:은}` 같은 자리를 채운다.
String fillTemplate(String template,
        {required String zone, required String field}) =>
    template.replaceAllMapped(_token, (m) {
      final word = m[1] == 'zone' ? zone : field;
      final josa = m[2];
      return josa == null ? word : withJosa(word, josa);
    });

/// 실행 환경이 바뀌어도 같은 값이 나오는 해시 (FNV-1a 32비트).
int stableHash(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h;
}

const _palaceTemplates = <GiColor, List<String>>{
  GiColor.hwangmyeong: [
    '{zone:이} 맑고 밝아요. {field} 쪽 일이 풀리는 흐름이에요.',
    '{zone}에 밝은 빛이 돌아요. {field:은} 지금 힘을 실어도 좋아요.',
  ],
  GiColor.hong: [
    '{zone}에 붉고 고운 빛이 돌아요. {field} 쪽에 반가운 소식이 있을 수 있어요.',
    '{zone:이} 화사해요. {field} 쪽에 설레는 일이 생길 수 있어요.',
  ],
  GiColor.jeok: [
    '{zone}에 붉은 기운이 짙어요. {field} 쪽에서는 말이 앞서기 쉬우니 한 박자 쉬어 가세요.',
    '{zone:이} 달아올라 있어요. {field} 쪽 일은 감정이 가라앉은 뒤에 정해 보세요.',
  ],
  GiColor.cheong: [
    '{zone}에 푸른 기운이 비쳐요. {field} 쪽 걱정은 적어 두고 하나씩 정리해 보세요.',
    '{zone:이} 푸르스름해요. {field} 쪽 긴장을 풀 시간을 따로 두세요.',
  ],
  GiColor.baek: [
    '{zone}의 빛이 옅어졌어요. {field} 쪽은 무리하지 말고 힘을 아끼세요.',
    '{zone:이} 창백해 보여요. {field} 쪽 일은 조금 덜어 내고 따뜻하게 쉬세요.',
  ],
  GiColor.am: [
    '{zone:이} 평소보다 어두워요. {field} 쪽은 서두르지 말고 재정비할 때예요.',
    '{zone}에 그늘이 졌어요. {field} 쪽은 쉬어 가면 다시 밝아져요.',
  ],
};

const _headlines = <GiColor, String>{
  GiColor.hwangmyeong: '{zone:이} 밝아요 · {field}에 좋은 흐름',
  GiColor.hong: '{zone}에 고운 빛 · {field}에 반가운 기운',
  GiColor.jeok: '{zone}에 붉은 기운 · 말을 아끼는 날',
  GiColor.cheong: '{zone}에 푸른 기운 · 마음을 가라앉히는 날',
  GiColor.baek: '{zone} 빛이 옅어요 · 힘을 아끼는 날',
  GiColor.am: '{zone:이} 어두워요 · 쉬어 가는 날',
};

const _advice = <GiColor, String>{
  GiColor.jeok: '오늘은 말을 아끼고, 화가 날 때는 대답을 10분만 미뤄 보세요. 붉은 기운은 쉬면 가라앉아요.',
  GiColor.cheong: '걱정은 적어 두면 가벼워져요. 오늘은 일찍 잠자리에 드세요.',
  GiColor.baek: '무리한 일정은 덜어 내고 따뜻한 것을 드세요. 기운은 쉬는 만큼 돌아와요.',
  GiColor.am: '서두르지 말고 쉬어 가세요. 얼굴빛은 잘 자고 잘 쉬면 다시 밝아져요.',
};

/// 분야별 한 줄: [좋음, 보통, 주의].
const _domainLines = <Domain, List<String>>{
  Domain.wealth: [
    '재물 흐름이 좋아요. 들어온 것을 잘 챙겨 두세요.',
    '재물은 평소와 같은 흐름이에요.',
    '지출이 새기 쉬워요. 급하지 않은 결제는 하루 미뤄 보세요.',
  ],
  Domain.career: [
    '일이 순조롭게 풀리는 흐름이에요. 미뤄 둔 이야기를 꺼내 보세요.',
    '일은 하던 대로 가면 좋아요.',
    '일이 더디게 느껴질 수 있어요. 중요한 것은 한 번 더 확인해 보세요.',
  ],
  Domain.love: [
    '사람을 끄는 기색이에요. 먼저 연락해 보기 좋아요.',
    '관계는 잔잔한 흐름이에요.',
    '서운함이 쌓이기 쉬워요. 말하기 전에 먼저 들어 주세요.',
  ],
  Domain.health: [
    '컨디션이 올라와 있어요. 가볍게 몸을 움직이기 좋아요.',
    '컨디션은 평소 수준이에요.',
    '피로가 얼굴에 비쳐요. 오늘은 일찍 쉬세요.',
  ],
  Domain.social: [
    '주변 사람들과 손발이 잘 맞는 흐름이에요.',
    '대인 관계는 무난해요.',
    '부탁이나 약속은 가볍게 잡는 편이 좋아요.',
  ],
};

/// 비교 대상을 가리키는 말. 예: "어제 아침보다".
String refLabel(RefType type, int gapDays, Slot refSlot) => switch (type) {
      RefType.intraday => '오늘 ${refSlot.label}보다',
      _ => gapDays <= 1
          ? '어제 ${refSlot.label}보다'
          : '$gapDays일 전 ${refSlot.label}보다',
    };

String _outlook(int index) {
  if (index >= 70) return '기색이 평소보다 한결 맑아요. 미뤄 둔 일을 꺼내기 좋은 날이에요.';
  if (index >= 58) return '기색이 평소보다 조금 밝아요. 하던 일에 힘을 실어 보세요.';
  if (index >= 43) return '기색이 평소와 비슷해요. 하던 대로 차분히 가면 좋아요.';
  if (index >= 30) return '기색이 평소보다 조금 가라앉았어요. 일정을 가볍게 가져가세요.';
  return '기색이 평소보다 많이 가라앉았어요. 오늘은 쉬어 가며 힘을 모으세요.';
}

class ComposedText {
  const ComposedText(this.text, this.templateIds, this.contextUsed);

  final ReadingText text;
  final List<String> templateIds;
  final List<String> contextUsed;
}

/// 판정 결과를 문장으로 옮긴다. 판정 자체는 바꾸지 않는다.
///
/// [context]는 대화에서 받은 오늘의 상황(수면·음주·컨디션)으로, 문장을 다듬는 데만 쓴다.
/// [seed]가 같으면 같은 문장 틀을 고른다.
ComposedText composeText({
  required ReadingStage stage,
  required List<PalaceReading> palaces,
  required int? index,
  required double? flowScore,
  required FlowRef? ref,
  required Map<String, double> domainScores,
  required int baselineDays,
  required bool baselineSameSlot,
  required double quality,
  required bool makeup,
  required int missingPalaces,
  required String seed,
  Map<String, Object?> context = const {},
  RuleParams params = RuleParams.defaults,
}) {
  if (stage == ReadingStage.first) {
    return const ComposedText(
      ReadingText(
        headline: '첫 기록을 남겼어요',
        outlook: '오늘 얼굴을 기준으로 삼아, 다음 측정부터 달라진 기색을 풀어 드려요. '
            '같은 시간대, 같은 자리에서 찍으면 더 정확해요.',
        advice: '타고난 관상은 지금 바로 볼 수 있어요.',
      ),
      ['first'],
      [],
    );
  }

  final ids = <String>[];
  double weight(PalaceReading p) =>
      (params.palaceWeights[p.palace] ?? 0) * p.score.abs();

  // 가장 두드러진 궁, 가장 두드러진 부정 기색
  PalaceReading? top;
  PalaceReading? topNegative;
  for (final p in palaces) {
    if (p.color == GiColor.pyeong) continue;
    if (top == null || weight(p) > weight(top)) top = p;
    if (p.score < 0 && (topNegative == null || weight(p) > weight(topNegative))) {
      topNegative = p;
    }
  }

  // 궁별 문장
  final palaceLines = <String, String>{};
  for (final p in palaces) {
    final variants = _palaceTemplates[p.color];
    final def = palaceById(p.palace);
    if (variants == null || def == null) continue;
    final i = stableHash('$seed|${p.palace}') % variants.length;
    palaceLines[p.palace] =
        fillTemplate(variants[i], zone: def.zoneLabel, field: def.field);
    ids.add('${p.palace}:${p.color.name}.${i + 1}');
  }

  // 헤드라인
  var headline = '평소와 같은 기색 · 무난한 하루';
  final topDef = top == null ? null : palaceById(top.palace);
  if (top != null && topDef != null) {
    headline = fillTemplate(_headlines[top.color]!,
        zone: topDef.zoneLabel, field: topDef.field);
    ids.add('head:${top.color.name}');
  } else {
    ids.add('head:pyeong');
  }

  // 흐름. flowScore는 궁별 상대 밝기 변화를 모은 값이지 얼굴 전체의 밝기 변화가 아니다.
  // 얼굴 전체의 변화는 노출 보정이 검증될 때까지 말하지 않는다 (설계서 4.3절).
  var flow = '';
  if (ref != null && flowScore != null) {
    final word = flowScore > params.noise
        ? '밝아졌어요'
        : (flowScore < -params.noise ? '가라앉았어요' : '비슷해요');
    flow = '${refLabel(ref.type, ref.gapDays, ref.point.slot)} '
        '주요 부위의 기색이 $word.';
  }

  // 분야
  final domains = <DomainLine>[
    for (final d in Domain.values)
      if (domainScores[d.name] != null)
        () {
          final level = levelOf(domainScores[d.name]!);
          final band = level >= 4 ? 0 : (level == 3 ? 1 : 2);
          return DomainLine(d, level, _domainLines[d]![band]);
        }(),
  ];

  // 조언: 부정 기색에는 회복 방법을, 그 밖에는 "얼굴은 사는 대로 바뀐다"는 관점을
  var advice = topNegative != null
      ? _advice[topNegative.color]!
      : (top != null
          ? '좋은 기색은 생활에서 나와요. 지금의 리듬을 이어 가세요.'
          : '기색이 고르게 유지되고 있어요. 지금의 생활 리듬을 이어 가세요.');
  ids.add('advice:${topNegative?.color.name ?? (top != null ? 'good' : 'even')}');

  // 답변에서 온 맥락: 문장에만 얹는다
  final used = <String>[];
  final lead = <String>[];
  bool negative(String palace) =>
      palaces.any((p) => p.palace == palace && p.score < 0);
  if (context['unwell'] == true) {
    lead.add('몸이 좋지 않다고 하셨으니 오늘 풀이는 가볍게만 보세요.');
    used.add('unwell');
  }
  if (context['sleep'] == 'short' &&
      (negative('namnyeo') || negative('jilaek'))) {
    lead.add('잠이 부족했다고 하셨죠. 눈 밑과 산근에도 그 기색이 비쳐요.');
    used.add('sleep');
  }
  if (context['alcohol'] == true && topNegative != null) {
    lead.add('어제 술자리의 영향일 수 있어요. 물을 넉넉히 드세요.');
    used.add('alcohol');
  }
  if (lead.isNotEmpty) advice = '${lead.join(' ')} $advice';

  final notes = <String>[
    if (stage == ReadingStage.early)
      '기준선을 만드는 중이에요 ($baselineDays/${params.maturityDays}일). 아직은 가볍게 참고해 주세요.',
    if (!baselineSameSlot) '같은 시간대 기록이 아직 적어 다른 시간대 기록과 견줬어요.',
    if (makeup) '화장한 상태라 색 판정이 덜 정확해요.',
    if (quality < params.minQuality) '측정 품질이 낮았어요. 밝고 고른 빛에서 다시 찍으면 더 정확해요.',
    if (missingPalaces > 0) '가려진 부위 $missingPalaces곳은 풀이에서 뺐어요.',
  ];

  return ComposedText(
    ReadingText(
      headline: headline,
      flow: flow,
      outlook: index == null ? '' : _outlook(index),
      palaceLines: palaceLines,
      domains: domains,
      advice: advice,
      luckyColor: topNegative == null ? null : luckyColorFor[topNegative.color],
      notes: notes,
    ),
    ids,
    used,
  );
}
