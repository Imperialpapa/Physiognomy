import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gisaek/core/reading_store.dart';
import 'package:gisaek/features/home/home_screen.dart';
import 'package:gisaek/features/home/home_shortcut.dart';
import 'package:gisaek/features/physiognomy/innate.dart';
import 'package:gisaek/features/physiognomy/innate_screen.dart';
import 'package:gisaek/features/saju/ganji.dart';
import 'package:gisaek/features/saju/profile_store.dart';
import 'package:gisaek/features/saju/profile_store_settings.dart';
import 'package:gisaek/features/saju/saju.dart';
import 'package:gisaek/features/saju/saju_text.dart';
import 'package:gisaek/features/saju/ui/saju_input_screen.dart';
import 'package:gisaek/features/saju/ui/saju_screen.dart';
import 'package:gisaek/features/saju/ui/saju_widgets.dart';

import 'support/sample_readings.dart';

// 사주 화면 흐름. 풀이 화면은 자개 빛이 계속 돌기 때문에 pumpAndSettle 을 쓰지 않는다.

const born2000 = SajuProfile(
  year: 2000,
  month: 1,
  day: 1,
  minuteOfDay: 720,
  gender: Gender.male,
);
final fixedNow = DateTime(2026, 12, 14, 9);

/// 화면 전환과 등장 연출이 끝날 만큼 시간을 보낸다.
Future<void> pumpFor(WidgetTester tester, [int milliseconds = 800]) async {
  for (var t = 0; t < milliseconds; t += 100) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// 폰 화면(360×740)에 글자를 1.3배로 키운 조건.
void usePhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2220);
  tester.view.devicePixelRatio = 3.0;
  tester.platformDispatcher.textScaleFactorTestValue = 1.3;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Finder get page => find.byType(Scrollable).first;

/// 풀이 맨 위에서 "대가의 다른 관점"으로 내려가는 들머리.
Finder get teaser => find.text('대가의 다른 관점 바로 보기');

Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    250,
    scrollable: page,
    maxScrolls: 120,
  );
  // 찾은 곳으로 옮겨 간 뒤의 화면을 그린다
  await tester.pump(const Duration(milliseconds: 100));
}

/// 화면을 끝까지 내려 보며 모든 부분을 한 번씩 그린다.
Future<void> scrollThrough(WidgetTester tester, [int steps = 30]) async {
  for (var i = 0; i < steps; i++) {
    await tester.drag(page, const Offset(0, -350));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Widget sajuScreen(
  SajuProfile profile, {
  FaceType? face,
  bool faceComingSoon = false,
  SajuProfileStore? profiles,
}) => MaterialApp(
  home: SajuScreen(
    profiles: profiles ?? MemorySajuProfileStore(profile),
    profile: profile,
    loadFaceType: face == null ? null : () async => face,
    faceComingSoon: faceComingSoon,
    now: fixedNow,
  ),
);

/// 브라우저 노릇을 하는 가짜 바로가기.
class FakeShortcut implements HomeShortcut {
  FakeShortcut({
    this.standalone = false,
    this.canPrompt = false,
    this.accept = true,
    this.browser = ShortcutBrowser.chrome,
  });

  @override
  bool standalone;
  @override
  bool canPrompt;
  bool accept;
  @override
  ShortcutBrowser browser;
  int prompts = 0;

  @override
  bool get supported => true;

  @override
  Future<bool> prompt() async {
    prompts++;
    canPrompt = false;
    return accept;
  }
}

void main() {
  testWidgets('생년월일을 넣으면 저장되고 풀이가 열린다', (tester) async {
    final profiles = MemorySajuProfileStore();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () =>
                    openSaju(context, profiles: profiles, faceComingSoon: true),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await pumpFor(tester);
    expect(find.text('태어난 날과 시각을 알려 주세요'), findsOneWidget);

    // 다 넣기 전에는 풀 수 없다
    FilledButton button() =>
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, '사주 풀기'));
    expect(button().onPressed, isNull);
    await tester.enterText(find.byKey(const Key('saju-date')), '20000101');
    await tester.pump();
    expect(button().onPressed, isNull);
    await tester.enterText(find.byKey(const Key('saju-time')), '1200');
    await tester.pump();
    expect(button().onPressed, isNotNull);

    // 넣는 대로 음력 날짜와 네 기둥을 미리 보여 준다
    expect(find.text('음력 1999년 11월 25일'), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is GanjiStack && w.ganji.hanja == '戊午'),
      findsNWidgets(2),
    ); // 일주와 시주

    await scrollTo(tester, find.widgetWithText(ChoiceChip, '남성'));
    await tester.tap(find.widgetWithText(ChoiceChip, '남성'));
    await tester.pump();
    // 풀기 버튼은 아래에 붙어 있어 스크롤하지 않아도 보인다
    await tester.tap(find.text('사주 풀기'));
    await pumpFor(tester, 4500);

    // 풀이: 己卯 丙子 戊午 戊午, 일간 戊
    expect(find.text('오늘의 운세'), findsOneWidget);
    await scrollTo(tester, find.text('큰 산의 기운'));
    expect(find.textContaining('2000년 1월 1일 12:00'), findsOneWidget);
    expect(find.textContaining('일주 무오'), findsOneWidget);
    final saved = (await profiles.load())!;
    expect(
      [saved.year, saved.month, saved.day, saved.minuteOfDay],
      [2000, 1, 1, 720],
    );
    expect(saved.gender, Gender.male);
    expect(saved.createdAt, isNotNull);
  });

  testWidgets('입력: 틀린 값은 까닭을 알려 준다', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SajuInputScreen(
          profiles: MemorySajuProfileStore(),
          now: DateTime(2026, 12, 14),
        ),
      ),
    );
    Future<void> date(String v) async {
      await tester.enterText(find.byKey(const Key('saju-date')), v);
      await tester.pump();
    }

    Future<void> time(String v) async {
      await tester.enterText(find.byKey(const Key('saju-time')), v);
      await tester.pump();
    }

    await time('0720');
    await date('20230230');
    expect(find.text('달력에 없는 날짜예요.'), findsOneWidget);
    await date('18991231');
    expect(find.text('1900년부터 넣을 수 있어요.'), findsOneWidget);
    await date('20261215');
    expect(find.text('아직 오지 않은 날이에요.'), findsOneWidget);
    await date('19900515');
    await time('2460');
    expect(find.text('시각은 00:00부터 23:59까지예요.'), findsOneWidget);
    await time('0720');
    expect(find.text('음력 1990년 4월 21일'), findsOneWidget);

    // 음력: 윤달이 있는 달에만 윤달을 고를 수 있다 (2023년은 윤2월)
    await tester.tap(find.widgetWithText(ChoiceChip, '음력'));
    await tester.pump();
    await date('20230101');
    expect(find.widgetWithText(FilterChip, '윤달'), findsNothing);
    await date('20230201');
    expect(find.text('양력 2023년 2월 20일'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, '윤달'));
    await tester.pump();
    expect(find.text('양력 2023년 3월 22일'), findsOneWidget);
    await date('20230230');
    expect(find.text('음력에 없는 날짜예요.'), findsOneWidget);

    // 시각을 모르면 시각 없이도 풀 수 있다
    await date('19900515');
    await time('');
    await tester.ensureVisible(find.text('태어난 시각을 몰라요'));
    await tester.tap(find.text('태어난 시각을 몰라요'));
    await tester.pump();
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '사주 풀기'),
    );
    expect(button.onPressed, isNotNull);
  });

  testWidgets('고치기: 넣어 둔 값이 채워져 있고, 처음 저장한 때는 그대로다', (tester) async {
    final created = DateTime.utc(2026, 11, 1);
    final profiles = MemorySajuProfileStore();
    SajuProfile? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push<SajuProfile>(
                MaterialPageRoute(
                  builder: (_) => SajuInputScreen(
                    profiles: profiles,
                    initial: SajuProfile(
                      year: 1988,
                      month: 7,
                      day: 1,
                      minuteOfDay: 600,
                      gender: Gender.female,
                      createdAt: created,
                    ),
                  ),
                ),
              );
            },
            child: const Text('열기'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.text('19880701'), findsOneWidget);
    expect(find.text('1000'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('saju-time')), '1030');
    await tester.pump();
    await tester.tap(find.text('고친 값으로 풀기'));
    await tester.pumpAndSettle();
    expect(result!.minuteOfDay, 630);
    expect(result!.createdAt, created);
    expect((await profiles.load())!.minuteOfDay, 630);
  });

  group('풀이 화면', () {
    testWidgets('폰 화면 + 큰 글자에서도 넘치지 않고, 구획이 모두 나온다', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(sajuScreen(born2000, face: FaceType.water));
      await pumpFor(tester, 3600);
      // 맨 위: 오늘의 운세 (2026-12-14 의 일진을 일간 戊에 비춘다)
      final today = fortunesAt(computeSaju(born2000)!, fixedNow).last;
      expect(find.text('오늘의 운세'), findsOneWidget);
      expect(
        find.text(
          '12월 14일 월요일, '
          '${today.ganji.label}일(${today.stemGod.label})',
        ),
        findsOneWidget,
      );
      expect(
        find.text('${godThemes[today.stemGod]!.keyword}의 날'),
        findsOneWidget,
      );
      expect(find.textContaining(godTips[today.stemGod]!), findsOneWidget);
      // 윤도보다 위, 화면의 첫머리에 있다
      expect(tester.getTopLeft(find.text('오늘의 운세')).dy, lessThan(140));
      await scrollTo(tester, find.byType(YundoCompass));

      await scrollTo(tester, find.text('큰 산의 기운'));
      await scrollTo(tester, find.textContaining('이번 달, 경자월'));
      await scrollTo(tester, find.textContaining('올해, 병오년'));
      await scrollTo(tester, find.text('戊土 · 큰 산'));
      await scrollTo(tester, find.text('보탬이 되는 기운'));
      await scrollTo(tester, find.textContaining('인성(印星)의 비중이 가장 커요'));
      // 2000년 1월생 남성: 역행, 2026년에는 둘째 대운(甲戌)
      await scrollTo(tester, find.textContaining('지금은 갑술 대운이에요'));
      expect(find.textContaining('역행, 대운수 8'), findsOneWidget);
      // 월지 子가 일지·시지의 午와 마주 본다
      await scrollTo(tester, find.textContaining('글자끼리의 합과 충'));
      await scrollThrough(tester, 1);
      expect(find.text('충'), findsWidgets);
      // 일간 戊(토)에게 보탬이 되는 수(水)를 얼굴형(수형)이 지녔다
      // 잘 맞는 배우자와 나의 낙
      final chart = computeSaju(born2000)!;
      await scrollTo(tester, find.textContaining('잘 맞는 배우자'));
      for (final m in matchPoints(chart)) {
        await scrollTo(tester, find.text(m.title));
        expect(find.text(m.text), findsOneWidget);
      }
      await scrollTo(tester, find.text(kMatchNote));
      await scrollTo(tester, find.textContaining('나의 낙'));
      await scrollTo(tester, find.text(joyRoot(chart)));
      await scrollTo(tester, find.text('오늘의 낙'));
      expect(find.text('서랍 한 칸 정리하고 뿌듯해하기'), findsOneWidget);
      await scrollTo(tester, find.text('얼굴이 사주를 채워 주는 상'));
      // 맨 아래: 대가의 다른 관점 (세 가지 눈, 긍정적인 면과 부정적인 면)
      final view = masterView(chart);
      await scrollTo(tester, find.text('대가의 다른 관점'));
      for (final l in lensesOf(chart)) {
        await scrollTo(tester, find.text(l.headline));
        expect(find.text(l.text), findsOneWidget);
      }
      await scrollTo(tester, find.text(lensVerdict(chart)));
      await scrollTo(tester, find.text('긍정적인 면'));
      await scrollTo(tester, find.text(view.bright.last.point));
      await scrollTo(tester, find.text('부정적인 면'));
      await scrollTo(tester, find.text(view.shadow.last.point));
      expect(find.textContaining(view.shadow.last.response), findsOneWidget);
      await scrollTo(tester, find.text('계산 근거'));
      await tester.tap(find.text('계산 근거'));
      await pumpFor(tester, 600);
      await scrollTo(tester, find.textContaining('대설 1999-12-07'));
      expect(find.textContaining('11:30 (동경 127.5도 지역시)'), findsOneWidget);
      await scrollThrough(tester, 6);
      expect(find.textContaining('오락용 풀이'), findsOneWidget);
    });

    testWidgets('맨 위의 들머리를 누르면 대가의 다른 관점으로 내려간다', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(sajuScreen(born2000));
      await pumpFor(tester);
      // 맨 위에는 오늘의 운세와 오늘의 낙, 그리고 들머리가 있다
      expect(find.text('오늘의 운세'), findsOneWidget);
      expect(find.textContaining('서랍 한 칸 정리하고'), findsOneWidget);
      expect(find.text('대가의 다른 관점'), findsNothing);
      // 글자를 키운 작은 화면에서는 들머리가 첫 화면 바로 아래에 걸린다
      await scrollTo(tester, teaser);
      await tester.ensureVisible(teaser);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(teaser);
      await pumpFor(tester, 6000);
      expect(tester.takeException(), isNull);
      final heading = find.text('대가의 다른 관점');
      expect(heading, findsOneWidget);
      final top = tester.getTopLeft(heading).dy;
      expect(top, greaterThan(0));
      expect(top, lessThan(300));
      expect(find.text('오늘의 운세'), findsNothing);
    });

    testWidgets('움직임을 줄인 화면에서도 들머리가 대가의 다른 관점으로 데려간다', (tester) async {
      usePhone(tester);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(sajuScreen(born2000));
      await tester.pumpAndSettle();
      await scrollTo(tester, teaser);
      await tester.ensureVisible(teaser);
      await tester.pumpAndSettle();
      await tester.tap(teaser);
      await pumpFor(tester, 3000);
      expect(tester.takeException(), isNull);
      final heading = find.text('대가의 다른 관점');
      expect(heading, findsOneWidget);
      expect(tester.getTopLeft(heading).dy, lessThan(300));
    });

    testWidgets('시각·성별을 모르고 얼굴 측정이 없는 곳(웹)', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        sajuScreen(
          const SajuProfile(year: 2024, month: 2, day: 4),
          faceComingSoon: true,
        ),
      );
      await pumpFor(tester, 3600);
      expect(find.text('오늘의 운세'), findsOneWidget);
      await scrollTo(tester, find.textContaining('시각 모름'));
      await scrollTo(tester, find.text('알아 둘 점'));
      expect(find.textContaining('17:27에 입춘이 들어요'), findsOneWidget);
      await scrollTo(tester, find.textContaining('넣으면 보여요'));
      await scrollTo(tester, find.textContaining('대운은 성별에 따라'));
      await scrollTo(tester, find.textContaining('관상은 휴대폰 앱으로 준비 중이에요'));
      await scrollThrough(tester, 8);
    });

    testWidgets('움직임 줄이기를 켜면 멈춰 있는 화면이 된다', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(sajuScreen(born2000));
      // 끝없이 도는 연출이 없어야 여기서 멈춘다
      await tester.pumpAndSettle();
      expect(find.text('오늘의 운세'), findsOneWidget);
      await scrollTo(tester, find.text('큰 산의 기운'));
      await tester.pumpAndSettle();
    });

    testWidgets('지우면 저장소가 비고 화면이 닫힌다', (tester) async {
      final profiles = MemorySajuProfileStore(born2000);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => openSaju(context, profiles: profiles),
              child: const Text('열기'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await pumpFor(tester, 3600);
      expect(find.text('오늘의 운세'), findsOneWidget);
      await tester.tap(find.byTooltip('생년월일 지우기'));
      await pumpFor(tester);
      await tester.tap(find.text('지우기'));
      await pumpFor(tester, 1200);
      expect(await profiles.load(), isNull);
      expect(find.text('오늘의 운세'), findsNothing);
      expect(find.text('열기'), findsOneWidget);
    });
  });

  group('홈', () {
    testWidgets('웹: 사주만 열고 관상은 준비 중이라고 알린다', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            measurement: false,
            sajuStore: MemorySajuProfileStore(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('생년월일을 넣으면 네 기둥과 오늘의 운을 풀어 드려요'), findsOneWidget);
      expect(find.text('관상 · 기색'), findsOneWidget);
      expect(find.text('휴대폰 앱으로 준비 중…'), findsOneWidget);
      expect(find.text('측정 시작'), findsNothing);

      // 눌러서 생년월일을 넣는 화면으로
      await tester.tap(find.text('사주'));
      await tester.pumpAndSettle();
      expect(find.text('태어난 날과 시각을 알려 주세요'), findsOneWidget);
    });

    testWidgets('웹: 넣어 둔 생년월일이 있으면 일간과 오늘의 일진을 보인다', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            measurement: false,
            sajuStore: MemorySajuProfileStore(born2000),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('나의 사주, 큰 산의 기운'), findsOneWidget);
      expect(find.textContaining('오늘은 '), findsOneWidget);
    });

    testWidgets('웹: 바로가기 만들기는 브라우저의 설치 창을 띄운다', (tester) async {
      usePhone(tester);
      final shortcut = FakeShortcut(canPrompt: true);
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            measurement: false,
            sajuStore: MemorySajuProfileStore(born2000),
            shortcut: shortcut,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('홈 화면에 바로가기 만들기'));
      await tester.pumpAndSettle();
      expect(shortcut.prompts, 1);
      expect(find.text('홈 화면에 바로가기를 만들었어요.'), findsOneWidget);
      // 만들고 나면 다시 권하지 않는다
      expect(find.text('홈 화면에 바로가기 만들기'), findsNothing);
    });

    testWidgets('웹: 설치 창이 없는 브라우저에서는 만드는 순서를 알려 준다', (tester) async {
      usePhone(tester);
      for (final browser in ShortcutBrowser.values) {
        final shortcut = FakeShortcut(browser: browser);
        await tester.pumpWidget(
          MaterialApp(
            home: HomeScreen(
              key: ValueKey(browser),
              measurement: false,
              sajuStore: MemorySajuProfileStore(),
              shortcut: shortcut,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('홈 화면에 바로가기 만들기'));
        await tester.pumpAndSettle();
        expect(shortcut.prompts, 0);
        for (final step in shortcutSteps(browser)) {
          expect(find.text(step), findsOneWidget);
        }
        expect(
          find.textContaining('생년월일을 한 번 더'),
          browser == ShortcutBrowser.iphone ? findsOneWidget : findsNothing,
        );
        // 다음 브라우저를 보기 전에 안내를 닫는다
        Navigator.of(
          tester.element(find.text(shortcutSteps(browser).first)),
        ).pop();
        await tester.pumpAndSettle();
      }
    });

    testWidgets('웹: 바로가기로 연 화면과 폰 앱에서는 권하지 않는다', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            measurement: false,
            sajuStore: MemorySajuProfileStore(),
            shortcut: FakeShortcut(standalone: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('홈 화면에 바로가기 만들기'), findsNothing);
      expect(find.text('휴대폰 앱으로 준비 중…'), findsOneWidget);
      expect(createHomeShortcut().supported, isFalse); // 웹이 아닌 곳
    });

    testWidgets('폰: 측정 버튼과 함께 사주 들머리가 있다', (tester) async {
      usePhone(tester);
      late ReadingStore store;
      await tester.runAsync(() async {
        final dir = await Directory.systemTemp.createTemp('gisaek_saju_home');
        addTearDown(() => dir.delete(recursive: true));
        store = ReadingStore(dir);
        await SettingsSajuProfileStore(store).save(born2000);
      });
      await tester.pumpWidget(MaterialApp(home: HomeScreen(store: store)));
      for (var i = 0; i < 25; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 8)),
        );
        await tester.pump();
      }
      expect(find.text('측정 시작'), findsOneWidget);
      expect(find.text('휴대폰 앱으로 준비 중…'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('나의 사주, 큰 산의 기운'),
        200,
        scrollable: page,
      );
    });
  });

  testWidgets('나의 관상: 얼굴형과 사주의 어울림을 함께 보인다', (tester) async {
    late ReadingStore store;
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('gisaek_saju_innate');
      addTearDown(() => dir.delete(recursive: true));
      // 폭도 턱도 넓은 토형 얼굴
      final reading = readingAt(
        DateTime(2026, 11, 18, 7, 30),
        metrics: const {
          'shape.faceW_cheek': 2.52,
          'shape.faceW_mouth': 2.3184,
          'shape.faceLen': 1.8,
          'shape.noseLen': 0.62,
          'shape.noseW': 0.52,
          'shape.mouthW': 0.80,
          'shape.browGap': 0.55,
          'shape.browH': 0.40,
          'shape.earL': 0.30,
          'shape.earR': 0.30,
        },
      );
      await File(
        '${dir.path}/readings.jsonl',
      ).writeAsString('${jsonEncode(reading.toJson())}\n');
      store = ReadingStore(dir);
    });
    Future<void> settle() async {
      for (var i = 0; i < 25; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 8)),
        );
        await tester.pump();
      }
    }

    // 생년월일이 없으면 넣는 길을 보인다
    await tester.pumpWidget(MaterialApp(home: InnateScreen(store: store)));
    await settle();
    expect(find.text('토형(土)'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('생년월일 넣기'),
      200,
      scrollable: page,
    );

    // 있으면: 일간 戊(토)와 얼굴형 토형이 같은 기운
    await tester.pumpWidget(
      MaterialApp(
        home: InnateScreen(
          key: const ValueKey('with saju'),
          store: store,
          sajuStore: MemorySajuProfileStore(born2000),
        ),
      ),
    );
    await settle();
    await tester.scrollUntilVisible(
      find.text('겉과 속이 같은 기운'),
      200,
      scrollable: page,
    );
    expect(find.text('사주 보기'), findsOneWidget);
  });

  group('저장과 문장', () {
    test('폰의 설정 파일에 두고, 다른 설정은 건드리지 않는다', () async {
      final dir = await Directory.systemTemp.createTemp('gisaek_saju_store');
      addTearDown(() => dir.delete(recursive: true));
      final store = ReadingStore(dir);
      final profiles = SettingsSajuProfileStore(store);
      expect(await profiles.load(), isNull);
      await store.saveWakeMinutes(6 * 60);
      await profiles.save(born2000);
      expect((await profiles.load())!.toJson(), born2000.toJson());
      expect(await store.loadWakeMinutes(), 360);
      await profiles.clear();
      expect(await profiles.load(), isNull);
      expect(await store.loadWakeMinutes(), 360);
    });

    test('문자열 저장소: 깨진 값은 없는 것으로 본다', () async {
      String? slot = '{이건 JSON 이 아니다';
      final profiles = StringSajuProfileStore(
        read: () async => slot,
        write: (v) async => slot = v,
      );
      expect(await profiles.load(), isNull);
      await profiles.save(born2000);
      expect((await profiles.load())!.year, 2000);
      await profiles.clear();
      expect(slot, isNull);
    });

    test('관상과 사주의 어울림: 여섯 갈래가 모두 긍정·중립의 문장이다', () {
      final c = computeSaju(born2000)!; // 일간 戊(토), 보탬이 되는 기운 수
      expect(faceCombo(FaceType.water, c).title, '얼굴이 사주를 채워 주는 상');
      expect(faceCombo(FaceType.earth, c).title, '겉과 속이 같은 기운');
      expect(faceCombo(FaceType.metal, c).title, '속의 기운이 밖으로 피어나는 상');
      expect(faceCombo(FaceType.wood, c).title, '얼굴이 나를 다듬는 상');
      expect(faceCombo(FaceType.wood, c).face, Ohaeng.wood);
      // 일간 庚(금): 토형 얼굴이 금을 낳는다
      final metal = computeSaju(
        const SajuProfile(year: 2024, month: 1, day: 7, minuteOfDay: 720),
      )!;
      expect(metal.dayMaster, Stem.gyeong);
      final combo = faceCombo(FaceType.earth, metal);
      expect(
        combo.title,
        metal.helpful == Ohaeng.earth ? '얼굴이 사주를 채워 주는 상' : '얼굴이 나를 북돋우는 상',
      );
    });

    test('세 가지 눈: 억부·조후·격국을 나란히 읽는다', () {
      final c = computeSaju(born2000)!; // 己卯 丙子 戊午 戊午
      final lenses = lensesOf(c);
      expect(lenses.map((l) => l.name), ['억부', '조후', '격국']);
      expect(lenses[0].headline, '신강, 보탬은 수(水)');
      expect(lenses[1].headline, '겨울에 태어나 화(火)가 반가움');
      expect(lenses[1].text, endsWith('사주 안에 이미 그 기운이 있어요.'));
      expect(lenses[2].headline, '정재격');
      expect(lenses[2].text, endsWith('월지 자(子)의 본기 癸(정재)로 잡았어요.'));
      // 조후가 찾는 화는 이미 있으니 억부의 수를 중심으로 본다
      expect(lensVerdict(c), startsWith('조후가 찾는 화(火)는 이미 사주 안에 있어요.'));

      // 겨울인데 화가 없으면 채우는 법을 함께 알린다
      final cold = computeSaju(
        const SajuProfile(year: 1960, month: 12, day: 21, minuteOfDay: 60),
      )!;
      final coldLenses = lensesOf(cold);
      expect(coldLenses[1].text, contains('글자로는 드러나 있지 않아요'));
      expect(coldLenses[1].text, endsWith(elementTips[Ohaeng.fire]!));
      expect(coldLenses[2].headline, '건록격');
      expect(coldLenses[2].text, endsWith('월지 자(子)는 일간 계(癸)의 건록 자리라 이렇게 불러요.'));

      // 어떤 사주든 세 눈과 맺음말이 빠지지 않는다
      final verdicts = <String>{};
      for (var y = 1950; y <= 2020; y += 3) {
        for (final m in [1, 4, 7, 10]) {
          final chart = computeSaju(
            SajuProfile(
              year: y,
              month: m,
              day: 5 + y % 20,
              minuteOfDay: 60 * (y % 24),
            ),
          )!;
          final three = lensesOf(chart);
          expect(three, hasLength(3));
          for (final l in three) {
            expect(l.headline, isNotEmpty);
            expect(l.text, isNot(contains('null')), reason: l.text);
            expect(l.text, endsWith('요.'), reason: l.text);
          }
          final verdict = lensVerdict(chart);
          expect(verdict, endsWith('요.'));
          verdicts.add(verdict.substring(0, 4));
        }
      }
      // 계절 부담 없음 · 같은 곳 · 이미 있음 · 갈림 네 가지가 모두 나온다
      expect(verdicts, hasLength(4));
    });

    test('잘 맞는 배우자: 내 사주만으로 네 가지를 읽고, 안 맞는 사람은 말하지 않는다', () {
      final c = computeSaju(born2000)!; // 己卯 丙子 戊午 戊午, 보탬은 수
      final points = matchPoints(c);
      expect(points.map((p) => p.glyph), ['午', '水', '癸', '卯']);
      expect(points[0].title, '배우자 자리, 정인');
      expect(points[0].text, startsWith('일지 오(午)는 배우자가 앉는 자리로 봐요.'));
      expect(points[1].text, contains('일간이 壬·癸인 사람'));
      expect(points[2].text, startsWith('내 일간 무(戊)와 계(癸)는 천간합이에요.'));
      expect(
        points[3].text,
        '토끼띠(입춘 기준)인 나는 양띠·돼지띠와 삼합, 개띠와 육합이라 어울림이 좋다고 봐요.',
      );

      const banned = ['이혼', '사별', '헤어', '안 맞', '맞지 않', '나쁜', '흉', '피하'];
      for (var y = 1950; y <= 2020; y += 3) {
        for (final m in [2, 5, 8, 11]) {
          final chart = computeSaju(
            SajuProfile(year: y, month: m, day: 10 + y % 15),
          )!;
          final four = matchPoints(chart);
          expect(four, hasLength(4));
          for (final p in four) {
            expect(p.text, isNot(contains('null')), reason: p.text);
            for (final word in banned) {
              expect(p.text, isNot(contains(word)), reason: p.text);
            }
          }
          // 일간의 합: 甲己 乙庚 丙辛 丁壬 戊癸
          const pairs = {
            '甲': '己', '乙': '庚', '丙': '辛', '丁': '壬', '戊': '癸', //
            '己': '甲', '庚': '乙', '辛': '丙', '壬': '丁', '癸': '戊',
          };
          expect(four[2].glyph, pairs[chart.dayMaster.hanja]);
        }
      }
      // 띠의 육합: 子丑 寅亥 卯戌 辰酉 巳申 午未
      const six = {
        '쥐': '소', '소': '쥐', '호랑이': '돼지', '돼지': '호랑이', //
        '토끼': '개', '개': '토끼', '용': '닭', '닭': '용',
        '뱀': '원숭이', '원숭이': '뱀', '말': '양', '양': '말',
      };
      for (var y = 1984; y < 1996; y++) {
        final chart = computeSaju(SajuProfile(year: y, month: 6, day: 15))!;
        final animal = chart.pillars.year.branch.animal;
        expect(
          matchPoints(chart)[3].text,
          contains('${six[animal]}띠와 육합'),
          reason: animal,
        );
      }
    });

    test('나의 낙: 내가 낳는 기운에서 찾고, 오늘의 낙은 날마다 바뀐다', () {
      final c = computeSaju(born2000)!; // 戊土 → 금
      expect(joyElement(c), Ohaeng.metal);
      expect(joyRoot(c), startsWith('토(土)인 나는 금(金)을 낳아요.'));
      expect(joyRoot(c), contains('만들고 다듬어 완성하는 데서'));
      expect(joyAmount(c), startsWith('사주에 식상이 글자로 드러나 있지 않아요.'));

      final today = fortunesAt(c, fixedNow).last;
      expect(joyOfDay(today, fixedNow), '서랍 한 칸 정리하고 뿌듯해하기');
      // 같은 날은 몇 시에 봐도 같다
      expect(
        joyOfDay(today, DateTime(2026, 12, 14, 23, 50)),
        joyOfDay(today, fixedNow),
      );
      // 한 달 동안 여러 가지가 돌아가며 나온다
      final month = <String>{};
      for (var d = 1; d <= 30; d++) {
        final day = DateTime(2026, 11, d, 9);
        final joy = joyOfDay(fortunesAt(c, day).last, day);
        expect(joy, isNotEmpty);
        month.add(joy);
      }
      expect(month.length, greaterThanOrEqualTo(10));
    });

    test('대가의 다른 관점: 좋은 면에는 겸손, 아쉬운 면에는 보완이 함께 붙는다', () {
      final v = masterView(computeSaju(born2000)!); // 신강, 인성 우세, 금 없음
      expect(v.bright, hasLength(3));
      expect(v.shadow, hasLength(3));
      expect(v.bright[0].point, contains('주관과 추진력'));
      expect(v.bright[0].response, contains('먼저 묻고'));
      expect(v.bright[1].point, contains('배우고 받아들이는 힘'));
      expect(v.shadow[0].point, contains('부딪치기 쉬워요'));
      expect(v.shadow[1].point, contains('실행이 늦어지거나'));
      expect(v.shadow[2].point, startsWith('금(金)의 기운이 글자로 드러나 있지 않아'));
      expect(v.shadow[2].response, elementTips[Ohaeng.metal]);

      // 어떤 사주든 양쪽 세 가지씩, 대응이 빠지지 않는다.
      // 아쉬운 면은 "그러기 쉽다"로만 말하고 단정하지 않는다.
      final strengths = <Strength>{};
      for (var y = 1950; y <= 2020; y += 3) {
        for (final m in [2, 5, 8, 11]) {
          final c = computeSaju(
            SajuProfile(
              year: y,
              month: m,
              day: 10 + y % 15,
              minuteOfDay: 60 * (y % 24),
            ),
          )!;
          strengths.add(c.strength);
          final view = masterView(c);
          expect(view.bright, hasLength(3));
          expect(view.shadow, hasLength(3));
          for (final p in [...view.bright, ...view.shadow]) {
            expect(p.point, isNotEmpty);
            expect(p.response, isNotEmpty);
          }
          for (final p in view.shadow) {
            expect(p.point, endsWith('쉬워요.'));
          }
        }
      }
      expect(strengths, Strength.values.toSet());
    });

    test('운의 문장', () {
      final c = computeSaju(born2000)!;
      final f = fortunesAt(c, fixedNow);
      // 세운 丙午: 戊 일간에게 丙은 편인
      expect(fortuneHeadline(f[0]), '탐구의 해 · 편인');
      expect(fortuneLines(f[0], c).first, contains('배움과 직관'));
      // 월운 庚子: 식신, 子가 일지 午와 충이고 보탬이 되는 수의 기운
      expect(fortuneHeadline(f[1]), '여유의 달 · 식신');
      final lines = fortuneLines(f[1], c).join(' ');
      expect(lines, contains('수(水)의 기운이 들어와'));
      expect(lines, contains('한 박자 쉬어 가요'));
      expect(elementBalanceText(c), contains('금(金)의 기운은 글자로 드러나 있지 않아요'));
      expect(dayMasterTitle(Stem.byeong), '丙火 · 태양');
      expect(dominantGroup(c), TenGodGroup.resource);
    });
  });
}
