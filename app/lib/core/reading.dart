import '../features/timeline/slot_clock.dart';

/// 측정 1회 (연속 3장 분석 결과). 설계서 9장 reading 테이블의 프로토타입 버전.
class Reading {
  const Reading({
    required this.id,
    required this.takenAt,
    required this.tzOffsetMin,
    required this.dayKey,
    required this.slot,
    required this.engineVersion,
    required this.quality,
    required this.metrics,
    this.frameQualities = const [],
    this.spread = const {},
    this.zones = const {},
    this.zoneCounts = const {},
    this.context = const {},
    this.cropPath,
    this.overlayPath,
    this.platform = '',
    this.warnings = const [],
  });

  final String id;

  /// 현지 시각.
  final DateTime takenAt;
  final int tzOffsetMin;

  /// 운세일 (아침 슬롯 시작 기준).
  final String dayKey;
  final Slot slot;
  final String engineVersion;

  /// 0~1.
  final double quality;
  final List<double> frameQualities;

  /// 지표 (프레임 중앙값).
  final Map<String, double> metrics;

  /// 지표별 프레임 간 표준편차.
  final Map<String, double> spread;

  /// 크롭 좌표 부위 사각형 [x1, y1, x2, y2].
  final Map<String, List<double>> zones;
  final Map<String, int> zoneCounts;

  /// 상황 태그: ringLight, glasses, makeup, bangs.
  final Map<String, Object?> context;

  /// 저장 폴더 기준 상대 경로.
  final String? cropPath;
  final String? overlayPath;
  final String platform;
  final List<String> warnings;

  bool flag(String key) => context[key] == true;

  Map<String, Object?> toJson() => {
        'id': id,
        'takenAt': takenAt.millisecondsSinceEpoch,
        'tzOffsetMin': tzOffsetMin,
        'dayKey': dayKey,
        'slot': slot.name,
        'engineVersion': engineVersion,
        'quality': _round(quality),
        'frameQualities': [for (final q in frameQualities) _round(q)],
        'metrics': _roundMap(metrics),
        'spread': _roundMap(spread),
        'zones': {
          for (final e in zones.entries)
            e.key: [for (final v in e.value) _round(v, 1)],
        },
        'zoneCounts': zoneCounts,
        'context': context,
        'crop': cropPath,
        'overlay': overlayPath,
        'platform': platform,
        if (warnings.isNotEmpty) 'warnings': warnings,
      };

  factory Reading.fromJson(Map<String, dynamic> j) => Reading(
        id: j['id'] as String,
        takenAt: DateTime.fromMillisecondsSinceEpoch(j['takenAt'] as int),
        tzOffsetMin: (j['tzOffsetMin'] as num?)?.toInt() ?? 0,
        dayKey: j['dayKey'] as String,
        slot: Slot.fromName(j['slot'] as String? ?? ''),
        engineVersion: j['engineVersion'] as String? ?? '',
        quality: (j['quality'] as num?)?.toDouble() ?? 0,
        frameQualities: [
          for (final q in (j['frameQualities'] as List?) ?? const [])
            (q as num).toDouble(),
        ],
        metrics: _doubleMap(j['metrics']),
        spread: _doubleMap(j['spread']),
        zones: {
          for (final e in ((j['zones'] as Map?) ?? const {}).entries)
            e.key as String: [
              for (final v in e.value as List) (v as num).toDouble(),
            ],
        },
        zoneCounts: {
          for (final e in ((j['zoneCounts'] as Map?) ?? const {}).entries)
            e.key as String: (e.value as num).toInt(),
        },
        context: Map<String, Object?>.from((j['context'] as Map?) ?? const {}),
        cropPath: j['crop'] as String?,
        overlayPath: j['overlay'] as String?,
        platform: j['platform'] as String? ?? '',
        warnings: [
          for (final w in (j['warnings'] as List?) ?? const []) w.toString(),
        ],
      );
}

double _round(double v, [int digits = 4]) =>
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
