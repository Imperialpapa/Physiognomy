import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gisaek/core/reading.dart';
import 'package:gisaek/core/reading_store.dart';
import 'package:gisaek/features/analysis/engine.dart';
import 'package:gisaek/features/history/csv_export.dart';
import 'package:gisaek/features/history/repeatability.dart';
import 'package:gisaek/features/timeline/slot_clock.dart';

Reading reading(DateTime t, Map<String, double> metrics,
        {Slot slot = Slot.morning, Map<String, double> spread = const {}}) =>
    Reading(
      id: ReadingStore.idFor(t),
      takenAt: t,
      tzOffsetMin: 540,
      dayKey: const SlotClock().dayKeyOf(t),
      slot: slot,
      engineVersion: kEngineVersion,
      quality: 0.9,
      metrics: metrics,
      spread: spread,
    );

void main() {
  group('세션 묶기', () {
    test('15분 이내 연속 측정은 한 세션', () {
      final t0 = DateTime(2026, 11, 2, 7, 0);
      final rs = [
        for (final m in [0, 1, 2, 20, 21, 60]) reading(t0.add(Duration(minutes: m)), {'x': 1}),
      ];
      final s = groupSessions(rs.reversed.toList());
      expect(s.map((e) => e.readings.length), [3, 2, 1]);
      expect(s.map((e) => e.index), [1, 2, 3]);
    });
  });

  group('반복성', () {
    // 3일 × 아침 세션 5회. 날짜 효과 0, 2, 4 / 측정 간 잡음 ±0.2
    const noise = [-0.2, -0.1, 0.0, 0.1, 0.2];
    final rs = <Reading>[
      for (var d = 0; d < 3; d++)
        for (var i = 0; i < 5; i++)
          reading(
            DateTime(2026, 11, 2 + d, 7, 30 + i),
            {'m': 2.0 * d + noise[i], 'face.L': 60 + d + noise[i] * 3},
            spread: {'m': 0.05},
          ),
    ];

    test('측정 간·일간 표준편차와 판정', () {
      final report = computeRepeatability(rs);
      expect(report.sessions, 3);
      expect(report.repeatSessions, 3);
      expect(report.daysPerSlot[Slot.morning], 3);
      final m = report.metrics.firstWhere((e) => e.metric == 'm');
      expect(m.withinSd, closeTo(0.158114, 1e-5)); // sd(noise)
      expect(m.withinDf, 12);
      expect(m.dayToDaySd, closeTo(2.0, 1e-9)); // sd(0, 2, 4)
      expect(m.dayDf, 2);
      expect(m.burstSd, closeTo(0.05, 1e-12));
      expect(m.ratio, closeTo(0.0790569, 1e-6));
      expect(m.verdict, RepeatVerdict.pass);
      final f = report.metrics.firstWhere((e) => e.metric == 'face.L');
      expect(f.ratio, closeTo(0.474342, 1e-5)); // 0.474 → 경계
      expect(f.verdict, RepeatVerdict.borderline);
      expect(report.keyResults.map((e) => e.metric), ['face.L']);
    });

    test('형태 지표는 측정 간 변동계수로 판정하고, 하루 한 세션이면 충분하다', () {
      final one = [
        for (var i = 0; i < 5; i++)
          reading(DateTime(2026, 11, 2, 7, 30 + i), {
            'shape.faceW_nose': 1.8 + noise[i] * 0.1, // sd 0.0158 → 0.88%
            'shape.earL': 0.3 + noise[i] * 0.04, // sd 0.00632 → 2.1%
            'shape.mouthAngle': 2 + noise[i] * 10, // sd 1.58°
            'pose.yaw': 1 + noise[i] * 10,
            'nose.dL': 3 + noise[i],
          }),
      ];
      final report = computeRepeatability(one);
      MetricRepeatability get(String k) =>
          report.metrics.firstWhere((e) => e.metric == k);

      final w = get('shape.faceW_nose');
      expect(w.criterion, RepeatCriterion.precision);
      expect(w.dayDf, 0); // 일간 변동은 없어도 판정한다
      expect(w.mean, closeTo(1.8, 1e-12));
      expect(w.score, closeTo(0.0087841, 1e-6));
      expect(w.verdict, RepeatVerdict.pass);
      expect(get('shape.earL').score, closeTo(0.0210819, 1e-6));
      expect(get('shape.earL').verdict, RepeatVerdict.borderline);
      final angle = get('shape.mouthAngle');
      expect(angle.isAbsolutePrecision, isTrue);
      expect(angle.score, closeTo(1.58114, 1e-5)); // 도 단위 그대로
      expect(angle.verdict, RepeatVerdict.fail);
      // 측정 조건은 판정하지 않고, 색 지표는 날짜가 모자라 보류
      expect(get('pose.yaw').verdict, RepeatVerdict.info);
      expect(get('nose.dL').verdict, RepeatVerdict.insufficient);
      expect(report.keyResultsFor(RepeatCriterion.precision).map((e) => e.metric),
          ['shape.faceW_nose', 'shape.earL', 'shape.mouthAngle']);
    });

    test('날짜가 부족하면 판정 보류', () {
      final two = rs.where((r) => r.takenAt.day < 4).toList();
      final m = computeRepeatability(two, metrics: ['m']).metrics.single;
      expect(m.dayDf, 1);
      expect(m.verdict, RepeatVerdict.insufficient);
    });

    test('시간대가 다른 날짜는 따로 계산한다', () {
      // 아침은 매일 같고, 저녁만 다르면 아침 일간 변동은 0이 아니라 저녁과 합쳐 계산
      final mixed = [
        for (var d = 0; d < 3; d++) ...[
          reading(DateTime(2026, 11, 2 + d, 7, 30), {'m': 0}),
          reading(DateTime(2026, 11, 2 + d, 7, 31), {'m': 0}),
          reading(DateTime(2026, 11, 2 + d, 20, 0), {'m': 10.0 + d}, slot: Slot.evening),
        ],
      ];
      final m = computeRepeatability(mixed, metrics: ['m']).metrics.single;
      // 아침: 편차 0 (df 2), 저녁: sd(10,11,12)=1 (df 2) → 합동 sqrt(2/4)
      expect(m.dayToDaySd, closeTo(0.707107, 1e-5));
      expect(m.dayDf, 4);
    });
  });

  group('저장 형식', () {
    test('JSON 왕복 (NaN은 빠지고, 값은 4자리 반올림)', () {
      final r = Reading(
        id: 'a',
        takenAt: DateTime(2026, 11, 2, 7, 30, 15, 250),
        tzOffsetMin: 540,
        dayKey: '2026-11-02',
        slot: Slot.midday,
        engineVersion: kEngineVersion,
        quality: 0.812345,
        frameQualities: const [0.8, 0.82],
        metrics: const {'face.L': 61.234567, 'bad': double.nan},
        spread: const {'face.L': 0.1},
        zones: const {
          'nose': [1.26, 2, 3, 4],
        },
        zoneCounts: const {'nose': 812},
        context: const {'ringLight': true},
        cropPath: 'crops/a.jpg',
        warnings: const ['w'],
      );
      final back = Reading.fromJson(
          jsonDecode(jsonEncode(r.toJson())) as Map<String, dynamic>);
      expect(back.takenAt, r.takenAt);
      expect(back.slot, Slot.midday);
      expect(back.quality, 0.8123);
      expect(back.metrics, {'face.L': 61.2346});
      expect(back.zones['nose'], [1.3, 2, 3, 4]);
      expect(back.zoneCounts['nose'], 812);
      expect(back.flag('ringLight'), isTrue);
      expect(back.flag('glasses'), isFalse);
      expect(back.warnings, ['w']);
    });

    test('저장소: 추가·불러오기·삭제·설정', () async {
      final dir = await Directory.systemTemp.createTemp('gisaek_test');
      addTearDown(() => dir.delete(recursive: true));
      final store = ReadingStore(dir);
      var changes = 0;
      final sub = store.changes.listen((_) => changes++);
      addTearDown(sub.cancel);
      Future<void> settle() => Future<void>.delayed(Duration.zero);
      expect(await store.loadAll(), isEmpty);
      expect(await store.loadWakeMinutes(), 420);
      await store.saveWakeMinutes(390);
      expect(await store.loadWakeMinutes(), 390);

      final result = BurstResult(
        metrics: const {'face.L': 60},
        spread: const {'face.L': 0.1},
        quality: 0.9,
        frameQualities: const [0.9, 0.9, 0.9],
        zoneRects: const {},
        zoneCounts: const {},
        cropJpg: utf8.encode('jpg'),
        overlayJpg: utf8.encode('jpg2'),
        framesUsed: 3,
        warnings: const [],
      );
      final t = DateTime(2026, 11, 2, 7, 30, 0, 123, 456); // 마이크로초까지 있는 시각
      final a = await store.add(
          result: result, takenAt: t, clock: const SlotClock(), context: const {}, platform: 'test');
      final b = await store.add(
          result: result,
          takenAt: t.add(const Duration(minutes: 1)),
          clock: const SlotClock(),
          context: const {},
          platform: 'test');
      // 깨진 줄이 섞여도 나머지는 읽는다
      await File('${dir.path}/readings.jsonl').writeAsString('{broken\n', mode: FileMode.append);
      final all = await store.loadAll();
      expect(all.map((r) => r.id), [a.id, b.id]);
      // 돌려준 측정과 다시 읽은 측정의 시각이 같아야 자기 자신을 "직전 측정"으로 고르지 않는다
      expect(all.first.takenAt, a.takenAt);
      expect(a.takenAt.isBefore(all.first.takenAt), isFalse);
      expect(all.first.slot, Slot.morning);
      expect(await store.fileOf(a.cropPath!).exists(), isTrue);
      await settle();
      expect(changes, 2); // 추가할 때마다 알림 (설정 저장은 알리지 않음)

      await store.delete({a.id});
      expect((await store.loadAll()).map((r) => r.id), [b.id]);
      expect(await store.fileOf(a.cropPath!).exists(), isFalse);

      await store.deleteAll();
      expect(await store.loadAll(), isEmpty);
      expect(await store.loadWakeMinutes(), 390); // 설정은 유지
      await settle();
      expect(changes, 4);
    });

    test('CSV: BOM, 헤더, 지표 열 순서', () {
      final rs = [
        reading(DateTime(2026, 11, 2, 7, 30), {'shape.mouthW': 0.9, 'face.L': 60, 'nose.dL': 1.5}),
        reading(DateTime(2026, 11, 2, 7, 31), {'face.L': 61}),
      ];
      final csv = buildReadingsCsv(rs, sessionOf: {rs.first.id: 1});
      expect(csv.startsWith('﻿'), isTrue);
      final lines = csv.substring(1).trim().split('\r\n');
      expect(lines.length, 3);
      final header = lines.first.split(',');
      expect(header.sublist(header.length - 3), ['face.L', 'nose.dL', 'shape.mouthW']);
      final row2 = lines[2].split(',');
      expect(row2.last, ''); // 없는 지표는 빈칸
      expect(lines[1].split(',')[4], '1'); // 세션 번호
    });
  });
}
