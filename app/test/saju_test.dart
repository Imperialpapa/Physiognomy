import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gisaek/features/saju/data/solar_terms_table.dart';
import 'package:gisaek/features/saju/ganji.dart';
import 'package:gisaek/features/saju/korea_time.dart';
import 'package:gisaek/features/saju/lunar_calendar.dart';
import 'package:gisaek/features/saju/saju.dart';
import 'package:gisaek/features/saju/solar_terms.dart';

// 사주 계산 검증.
//
// test/fixtures/saju_reference.json 은 다른 구현으로 낸 기준 답이다
// (tool/gen_saju_tables.py: lunar_python, korean_lunar_calendar, tzdata).

Map<String, dynamic> loadReference() =>
    jsonDecode(File('test/fixtures/saju_reference.json').readAsStringSync())
        as Map<String, dynamic>;

List<String> hanjaOf(Pillars p) => [
  p.year.hanja,
  p.month.hanja,
  p.day.hanja,
  p.hour!.hanja,
];

SajuChart chartOf(
  int y,
  int m,
  int d, {
  int? hour,
  int minute = 0,
  bool lunar = false,
  bool leap = false,
  Gender? gender,
  bool localMeanTime = true,
  bool lateZiSameDay = false,
}) => computeSaju(
  SajuProfile(
    year: y,
    month: m,
    day: d,
    lunar: lunar,
    leapMonth: leap,
    minuteOfDay: hour == null ? null : hour * 60 + minute,
    gender: gender,
    localMeanTime: localMeanTime,
    lateZiSameDay: lateZiSameDay,
  ),
)!;

void main() {
  final ref = loadReference();

  group('간지 표', () {
    test('60갑자 번호는 천간·지지와 오간다', () {
      for (var i = 0; i < 60; i++) {
        expect(Ganji.fromIndex(i).index, i);
      }
      expect(Ganji.fromIndex(0).hanja, '甲子');
      expect(Ganji.fromIndex(59).hanja, '癸亥');
      expect(Ganji.fromIndex(-1).hanja, '癸亥');
    });

    test('십성', () {
      // 甲 일간
      const expected = {
        Stem.gap: TenGod.bigyeon,
        Stem.eul: TenGod.geopjae,
        Stem.byeong: TenGod.siksin,
        Stem.jeong: TenGod.sanggwan,
        Stem.mu: TenGod.pyeonjae,
        Stem.gi: TenGod.jeongjae,
        Stem.gyeong: TenGod.pyeongwan,
        Stem.sin: TenGod.jeonggwan,
        Stem.im: TenGod.pyeonin,
        Stem.gye: TenGod.jeongin,
      };
      expected.forEach((s, g) => expect(tenGodOf(Stem.gap, s), g));
      // 癸 일간에게 戊는 정관, 丙은 정재
      expect(tenGodOf(Stem.gye, Stem.mu), TenGod.jeonggwan);
      expect(tenGodOf(Stem.gye, Stem.byeong), TenGod.jeongjae);
      // 지지는 본기로 본다: 子의 본기는 癸, 午의 본기는 丁
      expect(Branch.ja.main, Stem.gye);
      expect(Branch.o.main, Stem.jeong);
      expect(elementOfGroup(Stem.byeong, TenGodGroup.wealth), Ohaeng.metal);
      expect(groupOf(Stem.byeong, Ohaeng.water), TenGodGroup.officer);
    });

    test('12운성: 건록과 제왕의 자리', () {
      const geonrok = {
        Stem.gap: Branch.in_,
        Stem.eul: Branch.myo,
        Stem.byeong: Branch.sa,
        Stem.jeong: Branch.o,
        Stem.mu: Branch.sa,
        Stem.gi: Branch.o,
        Stem.gyeong: Branch.sin,
        Stem.sin: Branch.yu,
        Stem.im: Branch.hae,
        Stem.gye: Branch.ja,
      };
      geonrok.forEach(
        (s, b) => expect(twelveStageOf(s, b), TwelveStage.geonrok),
      );
      expect(twelveStageOf(Stem.gap, Branch.myo), TwelveStage.jewang);
      expect(twelveStageOf(Stem.gap, Branch.hae), TwelveStage.jangsaeng);
      expect(twelveStageOf(Stem.eul, Branch.o), TwelveStage.jangsaeng);
      expect(twelveStageOf(Stem.byeong, Branch.sul), TwelveStage.myo);
    });

    test('합과 충', () {
      expect(stemsCombine(Stem.gap, Stem.gi), isTrue);
      expect(stemCombineElement(Stem.gi, Stem.gap), Ohaeng.earth);
      expect(stemCombineElement(Stem.jeong, Stem.im), Ohaeng.wood);
      expect(stemCombineElement(Stem.mu, Stem.gye), Ohaeng.fire);
      expect(stemsClash(Stem.gap, Stem.gyeong), isTrue);
      expect(stemsClash(Stem.mu, Stem.gap), isFalse);
      expect(branchesCombine(Branch.ja, Branch.chuk), isTrue);
      expect(branchesCombine(Branch.in_, Branch.hae), isTrue);
      expect(branchesCombine(Branch.o, Branch.mi), isTrue);
      expect(branchesCombine(Branch.ja, Branch.o), isFalse);
      expect(branchesClash(Branch.ja, Branch.o), isTrue);
      expect(branchesClash(Branch.sa, Branch.hae), isTrue);
    });

    test('신살의 자리', () {
      expect(dohwaOf(Branch.in_), Branch.myo);
      expect(dohwaOf(Branch.ja), Branch.yu);
      expect(yeokmaOf(Branch.o), Branch.sin);
      expect(yeokmaOf(Branch.yu), Branch.hae);
      expect(hwagaeOf(Branch.myo), Branch.mi);
      expect(cheoneulOf(Stem.gap), [Branch.chuk, Branch.mi]);
      expect(cheoneulOf(Stem.sin), [Branch.o, Branch.in_]);
      expect(munchangOf(Stem.gap), Branch.sa);
    });
  });

  group('절기', () {
    test('표의 값: 알려진 입춘 시각 (한국 시각)', () {
      DateTime kst(int y) => jeolOf(y, 2).utc.add(const Duration(hours: 9));
      // 2024-02-04 17:27, 2025-02-03 23:10, 2026-02-04 05:02
      expect(kst(2024).toIso8601String().substring(0, 16), '2024-02-04T17:27');
      expect(kst(2025).toIso8601String().substring(0, 16), '2025-02-03T23:10');
      expect(kst(2026).toIso8601String().substring(0, 16), '2026-02-04T05:02');
    });

    test('표와 간이 천문식은 서로 다른 계산인데 20분 안에서 일치한다', () {
      var worst = 0;
      for (var y = kJeolFirstYear; y <= kJeolLastYear; y++) {
        for (var m = 1; m <= 12; m++) {
          final diff = jeolOf(
            y,
            m,
          ).utc.difference(estimateJeolUtc(y, m)).inSeconds.abs();
          if (diff > worst) worst = diff;
        }
      }
      expect(worst, lessThan(20 * 60), reason: '최대 차이 $worst초');
    });

    test('앞뒤의 절을 찾는다', () {
      final t = DateTime.utc(2024, 2, 4, 8, 0); // 입춘(08:27 UTC) 27분 전
      expect(jeolAtOrBefore(t).name, '소한');
      expect(jeolAfter(t).name, '입춘');
      final after = DateTime.utc(2024, 2, 4, 9, 0);
      expect(jeolAtOrBefore(after).name, '입춘');
      expect(jeolAtOrBefore(after).sajuYear, 2024);
      expect(jeolAtOrBefore(t).sajuYear, 2023);
      expect(jeolAfter(DateTime.utc(2024, 12, 31)).year, 2025);
      // 표 밖의 해도 이어진다
      expect(jeolAtOrBefore(DateTime.utc(2150, 6, 20)).name, '망종');
    });
  });

  group('네 기둥: 다른 구현과 대조', () {
    final charts = (ref['charts'] as List).cast<Map<String, dynamic>>();

    test('팔자 ${charts.length}건 (자시에 날이 바뀌는 방식, 야자시 방식)', () {
      for (final row in charts) {
        final t = (row['t'] as List).cast<int>();
        final local = DateTime.utc(t[0], t[1], t[2], t[3], t[4]);
        final utc = local.subtract(const Duration(hours: 8)); // 베이징 시각
        expect(
          hanjaOf(pillarsAt(utc: utc, local: local)),
          row['sect1'],
          reason: '$t',
        );
        expect(
          hanjaOf(pillarsAt(utc: utc, local: local, lateZiSameDay: true)),
          row['sect2'],
          reason: '$t 야자시',
        );
      }
    });

    test('일진: 2000-01-01 戊午, 2024-01-01 甲子', () {
      expect(dayGanji(dayNumberOf(2000, 1, 1)).hanja, '戊午');
      expect(dayGanji(dayNumberOf(2024, 1, 1)).hanja, '甲子');
      expect(dayGanji(dayNumberOf(1900, 1, 1)).hanja, '甲戌');
    });
  });

  group('한국 음력', () {
    final rows = (ref['lunar'] as List).cast<List<dynamic>>();

    test('양력 ↔ 음력 ${rows.length}건', () {
      for (final r in rows) {
        final v = r.cast<int>();
        final lunar = LunarDate(v[3], v[4], v[5], leap: v[6] == 1);
        expect(solarToLunar(v[0], v[1], v[2]), lunar, reason: '$v');
        expect(
          lunarToSolar(v[3], v[4], v[5], leap: v[6] == 1),
          DateTime.utc(v[0], v[1], v[2]),
          reason: '$v',
        );
      }
    });

    test('설날과 윤달', () {
      expect(lunarToSolar(2024, 1, 1), DateTime.utc(2024, 2, 10));
      expect(lunarToSolar(2026, 1, 1), DateTime.utc(2026, 2, 17));
      expect(lunarToSolar(2025, 8, 15), DateTime.utc(2025, 10, 6));
      expect(lunarLeapMonth(2023), 2);
      expect(lunarLeapMonth(2025), 6);
      expect(lunarLeapMonth(2024), 0);
      expect(lunarMonthDays(2025, 6, leap: true), isNotNull);
      // 없는 윤달, 없는 날짜, 표 밖
      expect(lunarToSolar(2024, 6, 1, leap: true), isNull);
      expect(lunarToSolar(2024, 1, 31), isNull);
      expect(lunarToSolar(2060, 1, 1), isNull);
      expect(solarToLunar(1890, 1, 1), isNull);
    });
  });

  group('한국 법정시', () {
    final rows = (ref['koreaTime'] as List).cast<List<dynamic>>();

    test('tzdata 와 대조 ${rows.length}건', () {
      for (final r in rows) {
        final v = r.cast<int>();
        final k = koreaTimeAt(DateTime.utc(v[0], v[1], v[2], v[3], v[4]));
        expect([k.offsetMinutes, k.dstMinutes], [v[5], v[6]], reason: '$v');
      }
    });

    test('표준시 변경과 서머타임', () {
      expect(koreaTimeAt(DateTime.utc(1958, 1, 1, 12)).offsetMinutes, 510);
      expect(koreaTimeAt(DateTime.utc(1958, 7, 1, 12)).offsetMinutes, 570);
      expect(koreaTimeAt(DateTime.utc(1988, 7, 1, 12)).dstMinutes, 60);
      expect(koreaTimeAt(DateTime.utc(2020, 7, 1, 12)).offsetMinutes, 540);
    });
  });

  group('사주 세우기', () {
    test('2000-01-01 정오: 己卯 丙子 戊午 戊午', () {
      final c = chartOf(2000, 1, 1, hour: 12);
      expect(hanjaOf(c.pillars), ['己卯', '丙子', '戊午', '戊午']);
      expect(c.dayMaster, Stem.mu);
      expect(c.lunar, const LunarDate(1999, 11, 25));
      // 보정: 12:00 → 지역시 11:30
      expect([c.clock!.hour, c.clock!.minute], [11, 30]);
      expect(c.prevJeol.name, '대설');
      expect(c.nextJeol.name, '소한');
    });

    test('입춘 앞뒤로 년주와 월주가 바뀐다', () {
      // 2024년 입춘은 2월 4일 17:27
      final before = chartOf(2024, 2, 4, hour: 17, minute: 20);
      final after = chartOf(2024, 2, 4, hour: 17, minute: 30);
      expect(
        [before.pillars.year.hanja, before.pillars.month.hanja],
        ['癸卯', '乙丑'],
      );
      expect(
        [after.pillars.year.hanja, after.pillars.month.hanja],
        ['甲辰', '丙寅'],
      );
      expect(before.notes.join(), contains('입춘이 드는 때와'));
      expect(before.notes.join(), contains('월주와 년주'));
    });

    test('지역시 보정이 시주의 경계를 30분 옮긴다', () {
      // 07:20 은 시계로는 진시, 지역시(06:50)로는 묘시
      final on = chartOf(1990, 5, 15, hour: 7, minute: 20);
      final off = chartOf(
        1990,
        5,
        15,
        hour: 7,
        minute: 20,
        localMeanTime: false,
      );
      expect(on.pillars.hour!.branch, Branch.myo);
      expect(off.pillars.hour!.branch, Branch.jin);
      expect(on.pillars.day, off.pillars.day);
      expect(on.notes.join(), contains('시주가 바뀌는 경계와 10분'));
    });

    test('밤 11시 뒤: 날이 바뀌는 방식과 야자시', () {
      // 23:40 → 지역시 23:10
      final next = chartOf(1990, 5, 15, hour: 23, minute: 40);
      final same = chartOf(
        1990,
        5,
        15,
        hour: 23,
        minute: 40,
        lateZiSameDay: true,
      );
      final noon = chartOf(1990, 5, 15, hour: 12);
      final noonNext = chartOf(1990, 5, 16, hour: 12);
      expect(next.pillars.day, noonNext.pillars.day);
      expect(same.pillars.day, noon.pillars.day);
      expect(next.pillars.hour, same.pillars.hour);
      expect(next.pillars.hour!.branch, Branch.ja);
      // 23:20 은 지역시로 22:50 이라 아직 해시다
      expect(
        chartOf(1990, 5, 15, hour: 23, minute: 20).pillars.hour!.branch,
        Branch.hae,
      );
    });

    test('서머타임과 옛 표준시', () {
      // 1988-07-01 10:00 (UTC+10) → UTC 00:00 → 지역시 08:30
      final dst = chartOf(1988, 7, 1, hour: 10);
      expect([dst.clock!.hour, dst.clock!.minute], [8, 30]);
      expect(dst.notes.join(), contains('서머타임'));
      // 보정을 꺼도 서머타임 1시간은 걷어 낸다
      final raw = chartOf(1988, 7, 1, hour: 10, localMeanTime: false);
      expect([raw.clock!.hour, raw.clock!.minute], [9, 0]);
      // 1958-01-01 은 표준시가 동경 127.5도라 보정할 것이 없다
      final old = chartOf(1958, 1, 1, hour: 10);
      expect([old.clock!.hour, old.clock!.minute], [10, 0]);
    });

    test('음력 입력은 양력으로 바꿔 세운다', () {
      final lunar = chartOf(1999, 11, 25, hour: 12, lunar: true);
      expect(hanjaOf(lunar.pillars), ['己卯', '丙子', '戊午', '戊午']);
      expect(lunar.solar, DateTime.utc(2000, 1, 1));
      // 윤달
      final leap = chartOf(2023, 2, 1, hour: 12, lunar: true, leap: true);
      expect(leap.solar, DateTime.utc(2023, 3, 22));
      expect(
        computeSaju(
          const SajuProfile(
            year: 2024,
            month: 6,
            day: 1,
            lunar: true,
            leapMonth: true,
          ),
        ),
        isNull,
      );
      expect(
        computeSaju(const SajuProfile(year: 2023, month: 2, day: 30)),
        isNull,
      );
    });

    test('시각을 모르면 시주 없이 세우고 그 사실을 알린다', () {
      final c = chartOf(1990, 5, 15);
      expect(c.pillars.hour, isNull);
      expect(c.hourKnown, isFalse);
      expect(c.pillars.positions, [
        PillarPos.day,
        PillarPos.month,
        PillarPos.year,
      ]);
      expect(c.elements.values.fold(0, (a, b) => a + b), 6);
      expect(c.notes.first, contains('시주 없이'));
      // 절이 드는 날이면 월주가 달라질 수 있다고 알린다
      final edge = chartOf(2024, 2, 4);
      expect(edge.notes.join(), contains('17:27에 입춘이 들어요'));
    });

    test('오행·십성 비중·신강신약', () {
      // 己卯 丙子 戊午 戊午: 토 3, 화 3, 목 1, 수 1
      final c = chartOf(2000, 1, 1, hour: 12);
      expect(c.elements, {
        Ohaeng.wood: 1,
        Ohaeng.fire: 3,
        Ohaeng.earth: 3,
        Ohaeng.metal: 0,
        Ohaeng.water: 1,
      });
      expect(c.richest, Ohaeng.fire);
      expect(c.scarcest, Ohaeng.metal);
      expect(c.groups.values.fold(0.0, (a, b) => a + b), closeTo(100, 1e-9));
      // 비겁: 己 10 + 戊 10 = 20, 인성: 丙 10 + 午 15 + 午 15 = 40,
      // 재성: 子 30, 관성: 卯 10
      expect(c.groups[TenGodGroup.self], closeTo(20, 1e-9));
      expect(c.groups[TenGodGroup.resource], closeTo(40, 1e-9));
      expect(c.groups[TenGodGroup.wealth], closeTo(30, 1e-9));
      expect(c.groups[TenGodGroup.officer], closeTo(10, 1e-9));
      expect(c.support, closeTo(60, 1e-9));
      expect(c.strength, Strength.strong);
      // 인성이 비겁보다 무거운 신강: 재성(수)이 보완 오행
      expect(c.helpfulGroup, TenGodGroup.wealth);
      expect(c.helpful, Ohaeng.water);
      expect(c.stemGod(PillarPos.day), isNull);
      expect(c.stemGod(PillarPos.month), TenGod.pyeonin);
      expect(c.branchGod(PillarPos.month), TenGod.jeongjae);
      expect(c.stage(PillarPos.day), TwelveStage.jewang);
    });

    test('조후: 겨울은 화, 여름은 수, 봄·가을은 부담이 적다', () {
      // 己卯 丙子 戊午 戊午: 子월(겨울), 화가 셋
      final winter = chartOf(2000, 1, 1, hour: 12);
      expect(winter.johu.season, Season.winter);
      expect(winter.johu.need, Ohaeng.fire);
      expect(winter.johu.present, isTrue);
      // 庚子 戊子 癸未 癸丑: 겨울인데 화가 없다
      final cold = chartOf(1960, 12, 21, hour: 1);
      expect(hanjaOf(cold.pillars), ['庚子', '戊子', '癸未', '癸丑']);
      expect(cold.johu.need, Ohaeng.fire);
      expect(cold.johu.present, isFalse);
      // 戊辰 己未 辛未 辛卯: 未월(여름), 수가 없다
      final summer = chartOf(1988, 7, 15, hour: 6, minute: 40);
      expect(summer.pillars.month.hanja, '己未');
      expect(summer.johu.season, Season.summer);
      expect(summer.johu.need, Ohaeng.water);
      expect(summer.johu.present, isFalse);
      // 월지와 계절: 寅卯辰 봄, 巳午未 여름, 申酉戌 가을, 亥子丑 겨울
      const seasons = {
        '寅': Season.spring, '卯': Season.spring, '辰': Season.spring, //
        '巳': Season.summer, '午': Season.summer, '未': Season.summer,
        '申': Season.autumn, '酉': Season.autumn, '戌': Season.autumn,
        '亥': Season.winter, '子': Season.winter, '丑': Season.winter,
      };
      final seen = <String>{};
      for (var m = 1; m <= 12; m++) {
        final c = chartOf(1990, m, 20, hour: 10);
        final branch = c.pillars.month.branch.hanja;
        seen.add(branch);
        expect(c.johu.season, seasons[branch], reason: branch);
        if (c.johu.need == null) {
          expect(c.johu.present, isFalse);
          expect(
            c.johu.season,
            anyOf(Season.spring, Season.autumn),
            reason: branch,
          );
        } else {
          expect(c.johu.present, c.elements[c.johu.need]! > 0);
        }
      }
      expect(seen, hasLength(12));
    });

    test('격국: 월지에서 틀을 잡는다', () {
      // 己卯 丙子 戊午 戊午: 子의 본기 癸는 정재, 천간에는 드러나지 않았다
      final c = chartOf(2000, 1, 1, hour: 12);
      expect(c.gyeokguk.name, '정재격');
      expect(c.gyeokguk.hanja, '正財格');
      expect(c.gyeokguk.god, TenGod.jeongjae);
      expect(c.gyeokguk.stem, Stem.gye);
      expect(c.gyeokguk.revealed, isFalse);
      expect(c.gyeokguk.bySeat, isFalse);

      // 庚子 己卯 甲寅 乙丑: 卯는 甲의 제왕 자리
      final blade = chartOf(1960, 3, 27, hour: 1);
      expect(hanjaOf(blade.pillars), ['庚子', '己卯', '甲寅', '乙丑']);
      expect(blade.gyeokguk.name, '양인격');
      expect(blade.gyeokguk.bySeat, isTrue);

      // 庚子 戊子 癸未 癸丑: 子는 癸의 건록 자리
      final rok = chartOf(1960, 12, 21, hour: 1);
      expect(rok.gyeokguk.name, '건록격');
      expect(rok.gyeokguk.hanja, '建祿格');
      expect(rok.gyeokguk.bySeat, isTrue);

      // 乙卯 庚辰 丙申, 시각 모름: 辰의 본기 戊는 숨어 있고 여기 乙이 드러났다
      final hiddenOut = chartOf(1975, 4, 20);
      expect(hiddenOut.pillars.month.hanja, '庚辰');
      expect(hiddenOut.dayMaster, Stem.byeong);
      expect(hiddenOut.gyeokguk.name, '정인격');
      expect(hiddenOut.gyeokguk.stem, Stem.eul);
      expect(hiddenOut.gyeokguk.revealed, isTrue);

      // 庚子 丙戌 戊子 癸丑: 戌의 본기 戊는 비견이고 드러난 다른 글자가 없다
      final peer = chartOf(1960, 10, 27, hour: 1);
      expect(hanjaOf(peer.pillars), ['庚子', '丙戌', '戊子', '癸丑']);
      expect(peer.gyeokguk.name, '비견격');
    });

    test('격국: 건록·양인은 옛 표와 같고, 나머지는 드러난 글자를 따른다', () {
      // 일간의 녹(祿)과 양인(羊刃) 자리. 12운성 계산을 거치지 않은 표다.
      const rokOf = {
        '甲': '寅', '乙': '卯', '丙': '巳', '丁': '午', '戊': '巳', //
        '己': '午', '庚': '申', '辛': '酉', '壬': '亥', '癸': '子',
      };
      const bladeOf = {'甲': '卯', '丙': '午', '戊': '午', '庚': '酉', '壬': '子'};
      final names = <String>{};
      for (var y = 1960; y <= 1990; y += 2) {
        for (var m = 1; m <= 12; m++) {
          for (final d in [3, 15, 27]) {
            for (final h in [1, 13]) {
              final c = chartOf(y, m, d, hour: h);
              final g = c.gyeokguk;
              final dm = c.dayMaster;
              final month = c.pillars.month.branch;
              final why = '${hanjaOf(c.pillars)} ${g.name}';
              names.add(g.name);
              expect(
                g.name == '건록격',
                rokOf[dm.hanja] == month.hanja,
                reason: why,
              );
              expect(
                g.name == '양인격',
                bladeOf[dm.hanja] == month.hanja,
                reason: why,
              );
              expect(g.bySeat, g.name == '건록격' || g.name == '양인격', reason: why);
              expect(month.hidden, contains(g.stem), reason: why);
              expect(g.god, tenGodOf(dm, g.stem), reason: why);
              final shown = {
                c.pillars.year.stem,
                c.pillars.month.stem,
                c.pillars.hour!.stem,
              };
              expect(g.revealed, shown.contains(g.stem), reason: why);
              if (g.bySeat) continue;
              final self = g.god.group == TenGodGroup.self;
              expect(
                g.name,
                self
                    ? (g.god == TenGod.bigyeon ? '비견격' : '월겁격')
                    : '${g.god.label}격',
                reason: why,
              );
              // 본기가 아닌 글자로 잡았다면 그 글자는 드러나 있어야 한다
              if (g.stem != month.main) {
                expect(g.revealed, isTrue, reason: why);
                expect(self, isFalse, reason: why);
              }
              // 비견·겁재로 잡았다면 드러난 다른 지장간이 없다
              if (self) {
                for (final s in month.hidden) {
                  if (tenGodOf(dm, s).group != TenGodGroup.self) {
                    expect(shown, isNot(contains(s)), reason: why);
                  }
                }
              }
            }
          }
        }
      }
      expect(names, {
        '정관격', '편관격', '정재격', '편재격', '식신격', '상관격', //
        '정인격', '편인격', '건록격', '양인격', '월겁격', '비견격',
      });
    });

    test('합충과 신살', () {
      // 己卯 丙子 戊午 戊午: 월지 子 – 일지 午 충, 월지 子 – 시지 午 충
      final c = chartOf(2000, 1, 1, hour: 12);
      final clashes = [
        for (final r in c.relations)
          if (r.kind == RelationKind.branchClash) r,
      ];
      expect(clashes, hasLength(2));
      expect(clashes.first.chars, '子午');
      expect(clashes.first.at, [PillarPos.month, PillarPos.day]);
      // 년지 卯(亥卯未)의 도화는 子 → 월지
      final dohwa = c.stars.firstWhere((s) => s.kind == StarKind.dohwa);
      expect(dohwa.at, contains(PillarPos.month));
    });
  });

  group('대운', () {
    final charts = (ref['charts'] as List).cast<Map<String, dynamic>>();

    test('방향과 간지: 다른 구현과 대조', () {
      var checked = 0;
      for (final row in charts) {
        final t = (row['t'] as List).cast<int>();
        final local = DateTime.utc(t[0], t[1], t[2], t[3], t[4]);
        final utc = local.subtract(const Duration(hours: 8));
        final p = pillarsAt(utc: utc, local: local);
        for (final gender in Gender.values) {
          final want = row[gender.name] as Map<String, dynamic>;
          final forward = p.year.stem.yang == (gender == Gender.male);
          expect(forward, want['forward'], reason: '$t $gender');
          final got = [
            for (var k = 1; k <= 8; k++)
              Ganji.fromIndex(p.month.index + (forward ? k : -k)).hanja,
          ];
          expect(got, want['daeun'], reason: '$t $gender');
          // 시작 시기: 절까지의 날 ÷ 3 (년)
          final jeol = forward ? jeolAfter(utc) : jeolAtOrBefore(utc);
          final years = jeol.utc.difference(utc).inSeconds.abs() / 86400 / 3;
          final s = (want['start'] as List).cast<int>();
          final wantYears =
              DateTime.utc(s[0], s[1], s[2]).difference(local).inHours /
              24 /
              365.2425;
          expect(years, closeTo(wantYears, 0.03), reason: '$t $gender');
          checked++;
        }
      }
      expect(checked, charts.length * 2);
    });

    test('대운수와 시작 시기', () {
      // 2000-01-01 12:00, 己卯년(음년)생 남성 → 역행. 대설(1999-12-07)까지 약 24.7일 → 8.2년
      final c = chartOf(2000, 1, 1, hour: 12, gender: Gender.male);
      final d = c.daeun!;
      expect(d.forward, isFalse);
      expect(d.jeol.name, '대설');
      expect(d.startYears, closeTo(8.2, 0.1));
      expect(d.number, 8);
      expect(d.periods, hasLength(10));
      expect(d.periods.first.ganji.hanja, '乙亥');
      expect(d.periods[1].ganji.hanja, '甲戌');
      expect(d.periods.first.age, 8);
      expect(d.periods[1].age, 18);
      expect(d.periods.first.startUtc.year, 2008);
      expect(d.indexAt(DateTime.utc(2005)), isNull);
      expect(d.indexAt(DateTime.utc(2026, 12, 14)), 1);
      // 여성은 순행
      final f = chartOf(2000, 1, 1, hour: 12, gender: Gender.female).daeun!;
      expect(f.forward, isTrue);
      expect(f.periods.first.ganji.hanja, '丁丑');
      expect(chartOf(2000, 1, 1, hour: 12).daeun, isNull);
    });
  });

  group('흐르는 운', () {
    test('세운·월운·일진', () {
      final c = chartOf(2000, 1, 1, hour: 12);
      final f = fortunesAt(c, DateTime(2026, 12, 14, 9));
      expect(f.map((x) => x.scope), FortuneScope.values);
      expect(f[0].ganji.hanja, '丙午'); // 2026년
      expect(f[1].ganji.hanja, '庚子'); // 대설 뒤의 子월
      expect(f[2].ganji, dayGanji(dayNumberOf(2026, 12, 14)));
      for (final x in f) {
        expect(x.level, inInclusiveRange(2, 5));
      }
      // 월운 庚子: 子가 일지 午와 충(−1), 子는 보완 오행 수(+1) → 3
      expect(f[1].clash, isTrue);
      expect(f[1].helpful, isTrue);
      expect(f[1].level, 3);
    });
  });

  test('입력값은 저장했다 읽어도 같다', () {
    final p = SajuProfile(
      year: 1988,
      month: 7,
      day: 1,
      lunar: true,
      leapMonth: false,
      minuteOfDay: 615,
      gender: Gender.female,
      localMeanTime: false,
      lateZiSameDay: true,
      createdAt: DateTime.utc(2026, 12, 14, 1, 2, 3),
    );
    final back = SajuProfile.fromJson(jsonDecode(jsonEncode(p.toJson())))!;
    expect(back.toJson(), p.toJson());
    expect(SajuProfile.fromJson(const {'year': 'x'}), isNull);
    expect(SajuProfile.fromJson(null), isNull);
    // 시각 모름, 성별 없음
    final bare = SajuProfile.fromJson(
      jsonDecode(
        jsonEncode(const SajuProfile(year: 1990, month: 5, day: 15).toJson()),
      ),
    )!;
    expect(bare.minuteOfDay, isNull);
    expect(bare.gender, isNull);
    expect(bare.localMeanTime, isTrue);
  });
}
