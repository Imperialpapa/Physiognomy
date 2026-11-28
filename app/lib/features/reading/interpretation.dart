import '../timeline/slot_clock.dart';
import 'baseline.dart';
import 'rules.dart';

// 풀이 1건의 기록. 설계서 9장 report 테이블의 프로토타입 버전이자,
// 학습 데이터의 "특징" 쪽이다 (설계서 10.4절).
//
// 문장만이 아니라 판정에 쓴 수치(z), 규칙·숫자·엔진 버전, 보여 준 문장 번호까지 남긴다.
// 나중에 어떤 규칙이 어떤 풀이를 냈는지, 사용자가 무엇을 봤는지 알아야 학습할 수 있다.

/// 기준선이 얼마나 찼는지.
enum ReadingStage {
  /// 비교할 지난 기록이 없다: 판정하지 않는다.
  first,

  /// 기준선을 만드는 중: 판정은 하되 가볍게 전한다.
  early,

  /// 기준선 완성.
  full;

  static ReadingStage fromName(String? name) => ReadingStage.values
      .firstWhere((s) => s.name == name, orElse: () => ReadingStage.first);
}

class PalaceReading {
  const PalaceReading({
    required this.palace,
    required this.color,
    required this.score,
    required this.stateZ,
    this.flowZ = const {},
  });

  /// 궁 id (rules.dart).
  final String palace;
  final GiColor color;
  final double score;

  /// 상태: 기준선 대비 z (dL, da, db, unif).
  final Map<String, double> stateZ;

  /// 흐름: 비교 대상 대비 z.
  final Map<String, double> flowZ;

  Map<String, Object?> toJson() => {
        'palace': palace,
        'color': color.name,
        'score': score,
        'stateZ': _roundMap(stateZ),
        if (flowZ.isNotEmpty) 'flowZ': _roundMap(flowZ),
      };

  factory PalaceReading.fromJson(Map<String, dynamic> j) => PalaceReading(
        palace: j['palace'] as String? ?? '',
        color: GiColor.fromName(j['color'] as String? ?? ''),
        score: (j['score'] as num?)?.toDouble() ?? 0,
        stateZ: _doubleMap(j['stateZ']),
        flowZ: _doubleMap(j['flowZ']),
      );
}

/// 얼굴 전체의 색 (노출 보정한 L*, a*, b*)과 기준선 대비 변화.
///
/// **기록만 한다.** 판정·기색 지수·문장 어디에도 쓰지 않는다 (규칙 r0.2). 측정 잡음이
/// 날마다의 변화보다 충분히 작은지 기록으로 확인한 뒤에 판정에 넣는다 (설계서 4.3절).
class GlobalReading {
  const GlobalReading({
    required this.values,
    required this.normVersion,
    this.stateZ = const {},
    this.flowZ = const {},
  });

  /// 보정한 값: L, a, b.
  final Map<String, double> values;

  /// 상태: 기준선 대비 z. 기준선에 이 특징이 없으면 비어 있다.
  final Map<String, double> stateZ;

  /// 흐름: 비교 대상 대비 z.
  final Map<String, double> flowZ;

  /// 노출 보정 계산식의 버전.
  final String normVersion;

  Map<String, Object?> toJson() => {
        'norm': normVersion,
        'values': _roundMap(values),
        if (stateZ.isNotEmpty) 'stateZ': _roundMap(stateZ),
        if (flowZ.isNotEmpty) 'flowZ': _roundMap(flowZ),
      };

  factory GlobalReading.fromJson(Map<String, dynamic> j) => GlobalReading(
        normVersion: j['norm'] as String? ?? '',
        values: _doubleMap(j['values']),
        stateZ: _doubleMap(j['stateZ']),
        flowZ: _doubleMap(j['flowZ']),
      );
}

class DomainLine {
  const DomainLine(this.domain, this.level, this.text);

  final Domain domain;

  /// 별 1~5개.
  final int level;
  final String text;

  Map<String, Object?> toJson() =>
      {'domain': domain.name, 'level': level, 'text': text};
}

/// 화면에 보여 주는 문장 (설계서 6.2절 출력 스키마의 골격).
class ReadingText {
  const ReadingText({
    required this.headline,
    this.flow = '',
    this.outlook = '',
    this.palaceLines = const {},
    this.domains = const [],
    this.advice = '',
    this.luckyColor,
    this.notes = const [],
  });

  final String headline;

  /// 비교 대상과 견준 흐름 한 줄.
  final String flow;
  final String outlook;

  /// 궁 id → 문장 (평이 아닌 궁만).
  final Map<String, String> palaceLines;
  final List<DomainLine> domains;
  final String advice;
  final String? luckyColor;

  /// 신뢰도·측정 조건에 관한 안내.
  final List<String> notes;

  Map<String, Object?> toJson() => {
        'headline': headline,
        'flow': flow,
        'outlook': outlook,
        'palaceLines': palaceLines,
        'domains': [for (final d in domains) d.toJson()],
        'advice': advice,
        if (luckyColor != null) 'luckyColor': luckyColor,
        if (notes.isNotEmpty) 'notes': notes,
      };

  factory ReadingText.fromJson(Map<String, dynamic> j) => ReadingText(
        headline: j['headline'] as String? ?? '',
        flow: j['flow'] as String? ?? '',
        outlook: j['outlook'] as String? ?? '',
        palaceLines: {
          for (final e in ((j['palaceLines'] as Map?) ?? const {}).entries)
            e.key as String: e.value.toString(),
        },
        domains: [
          for (final d in (j['domains'] as List?) ?? const [])
            if (d is Map && Domain.fromName(d['domain'] as String? ?? '') != null)
              DomainLine(
                Domain.fromName(d['domain'] as String)!,
                (d['level'] as num?)?.toInt() ?? 3,
                d['text'] as String? ?? '',
              ),
        ],
        advice: j['advice'] as String? ?? '',
        luckyColor: j['luckyColor'] as String?,
        notes: [for (final n in (j['notes'] as List?) ?? const []) n.toString()],
      );
}

class Interpretation {
  const Interpretation({
    required this.readingId,
    required this.readingIds,
    required this.createdAt,
    required this.dayKey,
    required this.slot,
    required this.engineVersion,
    required this.ruleVersion,
    required this.paramsVersion,
    required this.stage,
    required this.baselineDays,
    required this.baselineSameSlot,
    required this.quality,
    required this.confidence,
    required this.palaces,
    required this.domainScores,
    required this.text,
    this.refType,
    this.refDayKey,
    this.refSlot,
    this.gapDays,
    this.index,
    this.flowScore,
    this.global,
    this.templateIds = const [],
    this.contextUsed = const [],
    this.source = 'template',
  });

  /// 이 풀이를 띄운 측정.
  final String readingId;

  /// 풀이에 함께 쓴 측정 (같은 날 같은 시간대의 측정을 모아 중앙값을 쓴다).
  final List<String> readingIds;
  final DateTime createdAt;
  final String dayKey;
  final Slot slot;
  final String engineVersion;
  final String ruleVersion;
  final String paramsVersion;

  final ReadingStage stage;
  final int baselineDays;
  final bool baselineSameSlot;
  final RefType? refType;
  final String? refDayKey;
  final Slot? refSlot;
  final int? gapDays;

  final double quality;

  /// 0~1 (설계서 5.2절).
  final double confidence;

  final List<PalaceReading> palaces;

  /// 기색 지수 0~100. 기준선이 없으면 null.
  final int? index;

  /// 비교 대상 대비 밝기 흐름: 궁별 상대 밝기 변화의 가중 평균 z. 비교 대상이 없으면 null.
  /// 얼굴 전체의 밝기 변화가 아니다 (그것은 [global]에 기록만 한다).
  final double? flowScore;

  /// 얼굴 전체의 색 변화 (기록만 함). 배경 기준이 없는 측정이면 null.
  final GlobalReading? global;

  /// 분야 id → 점수 (−2~+2).
  final Map<String, double> domainScores;

  final ReadingText text;

  /// 보여 준 문장 틀의 번호 (사용자가 무엇을 봤는지의 기록).
  final List<String> templateIds;

  /// 문장을 다듬는 데 쓴 답변 항목. 판정에는 쓰지 않는다.
  final List<String> contextUsed;

  /// 문장을 쓴 경로: template | on_device | server | byok.
  final String source;

  PalaceReading? palace(String id) {
    for (final p in palaces) {
      if (p.palace == id) return p;
    }
    return null;
  }

  Map<String, Object?> toJson() => {
        'readingId': readingId,
        'readingIds': readingIds,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'dayKey': dayKey,
        'slot': slot.name,
        'engineVersion': engineVersion,
        'ruleVersion': ruleVersion,
        'paramsVersion': paramsVersion,
        'stage': stage.name,
        'baselineDays': baselineDays,
        'baselineSameSlot': baselineSameSlot,
        if (refType != null) 'refType': refType!.name,
        if (refDayKey != null) 'refDayKey': refDayKey,
        if (refSlot != null) 'refSlot': refSlot!.name,
        if (gapDays != null) 'gapDays': gapDays,
        'quality': _round(quality),
        'confidence': _round(confidence),
        'palaces': [for (final p in palaces) p.toJson()],
        if (index != null) 'index': index,
        if (flowScore != null) 'flowScore': _round(flowScore!),
        if (global != null) 'global': global!.toJson(),
        'domainScores': _roundMap(domainScores),
        'text': text.toJson(),
        'templateIds': templateIds,
        if (contextUsed.isNotEmpty) 'contextUsed': contextUsed,
        'source': source,
      };

  factory Interpretation.fromJson(Map<String, dynamic> j) => Interpretation(
        readingId: j['readingId'] as String,
        readingIds: [
          for (final v in (j['readingIds'] as List?) ?? const []) v.toString(),
        ],
        createdAt:
            DateTime.fromMillisecondsSinceEpoch((j['createdAt'] as num).toInt()),
        dayKey: j['dayKey'] as String,
        slot: Slot.fromName(j['slot'] as String? ?? ''),
        engineVersion: j['engineVersion'] as String? ?? '',
        ruleVersion: j['ruleVersion'] as String? ?? '',
        paramsVersion: j['paramsVersion'] as String? ?? '',
        stage: ReadingStage.fromName(j['stage'] as String?),
        baselineDays: (j['baselineDays'] as num?)?.toInt() ?? 0,
        baselineSameSlot: j['baselineSameSlot'] == true,
        refType: RefType.fromName(j['refType'] as String?),
        refDayKey: j['refDayKey'] as String?,
        refSlot: j['refSlot'] == null
            ? null
            : Slot.fromName(j['refSlot'] as String),
        gapDays: (j['gapDays'] as num?)?.toInt(),
        quality: (j['quality'] as num?)?.toDouble() ?? 0,
        confidence: (j['confidence'] as num?)?.toDouble() ?? 0,
        palaces: [
          for (final p in (j['palaces'] as List?) ?? const [])
            if (p is Map) PalaceReading.fromJson(Map<String, dynamic>.from(p)),
        ],
        index: (j['index'] as num?)?.toInt(),
        flowScore: (j['flowScore'] as num?)?.toDouble(),
        global: j['global'] is Map
            ? GlobalReading.fromJson(
                Map<String, dynamic>.from(j['global'] as Map))
            : null,
        domainScores: _doubleMap(j['domainScores']),
        text: ReadingText.fromJson(
            Map<String, dynamic>.from((j['text'] as Map?) ?? const {})),
        templateIds: [
          for (final v in (j['templateIds'] as List?) ?? const []) v.toString(),
        ],
        contextUsed: [
          for (final v in (j['contextUsed'] as List?) ?? const []) v.toString(),
        ],
        source: j['source'] as String? ?? 'template',
      );
}

double _round(double v, [int digits = 3]) =>
    v.isFinite ? double.parse(v.toStringAsFixed(digits)) : 0;

Map<String, double> _roundMap(Map<String, double> m) => {
      for (final e in m.entries)
        if (e.value.isFinite) e.key: _round(e.value),
    };

Map<String, double> _doubleMap(Object? o) => {
      if (o is Map)
        for (final e in o.entries)
          if (e.value is num) e.key as String: (e.value as num).toDouble(),
    };
