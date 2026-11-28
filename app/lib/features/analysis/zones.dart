// 측정 부위와 지표 이름. 설계서 2.1절(12궁)과 4.4절(부위별 지표).
//
// 좌/우는 피사체 기준이다. 크롭은 거울상(셀카 화면과 같은 방향)이라 "좌"가 화면 왼쪽에 보인다.

class ZoneDef {
  const ZoneDef(this.id, this.label, this.palace, this.color, {this.lips = false});

  final String id;
  final String label;

  /// 대응하는 궁 (해석 단계에서 사용).
  final String palace;

  /// 디버그 오버레이 색 (0xRRGGBB).
  final int color;

  /// 입술 화소를 쓰는 부위인지 (나머지는 피부 화소).
  final bool lips;
}

const zoneDefs = <ZoneDef>[
  ZoneDef('indang', '인당', '명궁', 0xFFD54F),
  ZoneDef('forehead', '이마 중앙', '관록궁', 0x4FC3F7),
  ZoneDef('foreheadL', '이마 좌', '복덕궁', 0x4FC3F7),
  ZoneDef('foreheadR', '이마 우', '복덕궁', 0x4FC3F7),
  ZoneDef('sangeun', '산근', '질액궁', 0xFFD54F),
  ZoneDef('nose', '준두', '재백궁', 0xFFD54F),
  ZoneDef('undereyeL', '누당 좌', '남녀궁', 0xBA68C8),
  ZoneDef('undereyeR', '누당 우', '남녀궁', 0xBA68C8),
  ZoneDef('cheekL', '관골 좌', '관골', 0xFF8A65),
  ZoneDef('cheekR', '관골 우', '관골', 0xFF8A65),
  ZoneDef('eyetailL', '어미 좌', '처첩궁', 0xBA68C8),
  ZoneDef('eyetailR', '어미 우', '처첩궁', 0xBA68C8),
  ZoneDef('chin', '턱', '지각', 0x81C784),
  ZoneDef('jawL', '턱 좌', '노복궁', 0x81C784),
  ZoneDef('jawR', '턱 우', '노복궁', 0x81C784),
  ZoneDef('lips', '입술', '출납관', 0xE57373, lips: true),
];

ZoneDef? zoneById(String id) {
  for (final z in zoneDefs) {
    if (z.id == id) return z;
  }
  return null;
}

/// 부위별 통계 이름 → 표시 이름.
const zoneStatLabels = <String, String>{
  'L': 'L*',
  'a': 'a*',
  'b': 'b*',
  'dL': 'ΔL*',
  'da': 'Δa*',
  'db': 'Δb*',
  'unif': '균일도',
  'shine': '윤기',
};

const shapeLabels = <String, String>{
  'faceW_cheek': '광대 폭',
  'faceW_nose': '얼굴 폭(코끝 높이)',
  'faceW_mouth': '턱 폭(입 높이)',
  'faceLen': '얼굴 길이(눈~턱)',
  'earL': '눈 뜬 정도 좌',
  'earR': '눈 뜬 정도 우',
  'mouthAngle': '입꼬리 각도(°)',
  'mouthW': '입 폭',
  'browGap': '미간 폭',
  'browH': '눈썹 높이',
  'browInnerH': '눈썹 안쪽 높이',
  'noseLen': '코 길이',
  'noseW': '코 폭',
};

const lightLabels = <String, String>{
  'faceL': '얼굴 밝기 L*',
  'lr': '좌우 볼 밝기 차 (L*)',
  'lrRel': '좌우 볼 밝기 차 (비율)',
  'clip': '하이라이트 클리핑 비율',
  'bgR': '배경 R',
  'bgG': '배경 G',
  'bgB': '배경 B',
  'warmth': '배경 따뜻함',
  'sideR': '얼굴 옆 배경 R',
  'sideG': '얼굴 옆 배경 G',
  'sideB': '얼굴 옆 배경 B',
  'sideSd': '얼굴 옆 배경 고르기 (밝기 산포)',
  'sideN': '얼굴 옆 배경 표본 수',
  'frameY': '화면 평균 밝기',
  'expoMs': '노출 시간(ms)',
  'iso': 'ISO',
};

const poseLabels = <String, String>{
  'yaw': '좌우 회전(°)',
  'pitch': '상하 기울기(°)',
  'roll': '좌우 기울기(°)',
};

const probLabels = <String, String>{
  'smile': '미소 확률',
  'eyeL': '눈 뜸 확률 좌',
  'eyeR': '눈 뜸 확률 우',
};

const faceStatLabels = <String, String>{
  'L': '얼굴 전체 L*',
  'a': '얼굴 전체 a*',
  'b': '얼굴 전체 b*',
  // 노출 보정한 값 (exposure.dart). 저장하지 않고 재료에서 계산한다.
  'Ln': '얼굴 전체 L* (노출 보정)',
  'an': '얼굴 전체 a* (노출 보정)',
  'bn': '얼굴 전체 b* (노출 보정)',
  'unif': '얼굴 전체 균일도',
};

String metricLabel(String key) {
  final dot = key.indexOf('.');
  if (dot < 0) return key;
  final group = key.substring(0, dot);
  final name = key.substring(dot + 1);
  final String? label = switch (group) {
    'face' => faceStatLabels[name],
    'shape' => shapeLabels[name],
    'light' => lightLabels[name],
    'pose' => poseLabels[name],
    'prob' => probLabels[name],
    _ => _zoneMetricLabel(group, name),
  };
  return label ?? key;
}

String? _zoneMetricLabel(String zoneId, String stat) {
  final z = zoneById(zoneId);
  final s = zoneStatLabels[stat];
  return (z == null || s == null) ? null : '${z.label} $s';
}

int _groupOrder(String group) {
  if (group == 'face') return 0;
  final zi = zoneDefs.indexWhere((z) => z.id == group);
  if (zi >= 0) return 1 + zi;
  return switch (group) {
    'shape' => 100,
    'light' => 101,
    'pose' => 102,
    'prob' => 103,
    _ => 200,
  };
}

int _nameOrder(String group, String name) {
  final List<String> order = switch (group) {
    'face' => faceStatLabels.keys.toList(),
    'shape' => shapeLabels.keys.toList(),
    'light' => lightLabels.keys.toList(),
    'pose' => poseLabels.keys.toList(),
    'prob' => probLabels.keys.toList(),
    _ => zoneStatLabels.keys.toList(),
  };
  final i = order.indexOf(name);
  return i < 0 ? 999 : i;
}

/// 표시 순서: 얼굴 전체 → 부위(정의 순) → 형태 → 조명 → 자세 → 확률.
int compareMetricKeys(String a, String b) {
  final da = a.indexOf('.');
  final db = b.indexOf('.');
  final ga = da < 0 ? a : a.substring(0, da);
  final gb = db < 0 ? b : b.substring(0, db);
  final c = _groupOrder(ga).compareTo(_groupOrder(gb));
  if (c != 0) return c;
  final na = da < 0 ? '' : a.substring(da + 1);
  final nb = db < 0 ? '' : b.substring(db + 1);
  final c2 = _nameOrder(ga, na).compareTo(_nameOrder(gb, nb));
  return c2 != 0 ? c2 : a.compareTo(b);
}

/// 반복성 판정에 쓰는 주요 지표 (설계서 12장).
/// 오색 판정에 쓰는 상대 색(ΔL*, Δa*, Δb*)은 "측정 간 변동 ≤ 일간 변동의 1/3"으로,
/// 부기·눈빛·입꼬리·미간 형태 지표는 측정 간 변동계수로 판정한다 (repeatability.dart).
final List<String> keyMetrics = [
  'face.L',
  'face.a',
  'face.b',
  'face.Ln',
  'face.an',
  'face.bn',
  for (final z in const [
    'indang',
    'forehead',
    'sangeun',
    'nose',
    'undereyeL',
    'undereyeR',
    'cheekL',
    'cheekR',
    'chin',
  ])
    for (final s in const ['dL', 'da', 'db']) '$z.$s',
  'shape.faceW_nose',
  'shape.faceW_mouth',
  'shape.earL',
  'shape.earR',
  'shape.mouthAngle',
  'shape.browGap',
  'shape.browInnerH',
];
