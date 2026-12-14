import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../ganji.dart';

// 사주 화면의 모양새.
//
// 소재는 사주 쪽의 물건에서 가져왔다: 흑칠(옻칠) 바탕, 금분으로 그은 가는 선,
// "나"(일간)에만 쓰는 자개 빛, 오행을 나타내는 오방색, 별 이름을 찍는 인주 빛 낙관.
// 색은 뜻이 있을 때만 쓴다 (오방색 = 오행, 자개 = 일간, 금 = 틀과 눈금).

abstract final class SajuColors {
  /// 흑칠 바탕과, 그 위에 한 겹 올린 판.
  static const lacquer = Color(0xFF0F0A0B);
  static const lacquerLift = Color(0xFF1B1314);
  static const lacquerEdge = Color(0xFF30221F);

  /// 금분.
  static const gold = Color(0xFFD2AE6D);

  /// 글자: 자개의 흰빛, 그보다 옅은 두 단계.
  static const ink = Color(0xFFF3EDE2);
  static const inkSoft = Color(0xFFBDB3A6);
  static const inkFaint = Color(0xFF91877C);

  /// 인주.
  static const seal = Color(0xFFC8321F);

  /// 자개. 처음과 끝이 같아 돌려도 이음매가 없다.
  static const pearl = [
    Color(0xFFBFEFE3),
    Color(0xFFF6C7E6),
    Color(0xFFC7D2FF),
    Color(0xFFFFF0BF),
    Color(0xFFBFEFE3),
  ];
}

/// 오방색: 목 청, 화 적, 토 황, 금 백, 수 흑(검은 바탕에서는 검푸른 빛으로).
Color elementColor(Ohaeng e) => switch (e) {
  Ohaeng.wood => const Color(0xFF2DB59A),
  Ohaeng.fire => const Color(0xFFE5443B),
  Ohaeng.earth => const Color(0xFFF0B429),
  Ohaeng.metal => const Color(0xFFF2EDE4),
  Ohaeng.water => const Color(0xFF5B84F0),
};

/// 오방색 위에 얹는 글자색.
Color onElementColor(Ohaeng e) =>
    e == Ohaeng.fire || e == Ohaeng.water ? SajuColors.ink : SajuColors.lacquer;

/// 한자를 그리는 명조 글꼴 (필요한 글자만 추린 Noto Serif KR).
const kHanjaFont = 'GisaekHanja';

/// 크게 보여 주는 한자의 글자 모양.
TextStyle hanjaStyle(double size, {Color? color, Paint? foreground}) =>
    TextStyle(
      fontFamily: kHanjaFont,
      fontSize: size,
      height: 1.1,
      fontWeight: FontWeight.w700,
      color: foreground == null ? (color ?? SajuColors.ink) : null,
      foreground: foreground,
    );

/// 자개 빛으로 칠하는 붓. [t]는 0~1 을 도는 값이고, 한 바퀴 돌면 처음과 같아진다.
Paint pearlPaint(Rect bounds, double t) => Paint()
  ..shader = LinearGradient(
    colors: SajuColors.pearl,
    transform: GradientRotation(2 * math.pi * t),
  ).createShader(bounds);

/// 사주 화면들이 쓰는 어두운 테마.
ThemeData sajuTheme() {
  const scheme = ColorScheme.dark(
    primary: SajuColors.gold,
    onPrimary: SajuColors.lacquer,
    secondary: SajuColors.gold,
    onSecondary: SajuColors.lacquer,
    surface: SajuColors.lacquer,
    onSurface: SajuColors.ink,
    onSurfaceVariant: SajuColors.inkSoft,
    surfaceContainerHighest: SajuColors.lacquerLift,
    outline: SajuColors.inkFaint,
    outlineVariant: SajuColors.lacquerEdge,
    error: Color(0xFFFF9A8A),
    onError: SajuColors.lacquer,
  );
  final base = ThemeData(
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: SajuColors.lacquer,
  );
  final text = base.textTheme.apply(
    bodyColor: SajuColors.ink,
    displayColor: SajuColors.ink,
  );
  return base.copyWith(
    textTheme: text.copyWith(
      // 본문은 줄 사이를 넉넉히
      bodyLarge: text.bodyLarge?.copyWith(height: 1.6),
      bodyMedium: text.bodyMedium?.copyWith(height: 1.55),
      bodySmall: text.bodySmall?.copyWith(
        height: 1.5,
        color: SajuColors.inkFaint,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: SajuColors.lacquer,
      foregroundColor: SajuColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    dividerTheme: DividerThemeData(
      color: SajuColors.gold.withValues(alpha: 0.22),
      thickness: 1,
      space: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: SajuColors.lacquerLift,
      hintStyle: const TextStyle(color: SajuColors.inkFaint),
      helperStyle: const TextStyle(color: SajuColors.inkSoft),
      labelStyle: const TextStyle(color: SajuColors.inkSoft),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: SajuColors.lacquerEdge),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: SajuColors.lacquerEdge),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: SajuColors.gold, width: 1.5),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: SajuColors.lacquerLift,
      selectedColor: SajuColors.gold,
      checkmarkColor: SajuColors.lacquer,
      side: const BorderSide(color: SajuColors.lacquerEdge),
      labelStyle: text.labelLarge?.copyWith(color: SajuColors.ink),
      secondaryLabelStyle: text.labelLarge?.copyWith(color: SajuColors.lacquer),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: SajuColors.gold,
        foregroundColor: SajuColors.lacquer,
        disabledBackgroundColor: SajuColors.lacquerLift,
        disabledForegroundColor: SajuColors.inkFaint,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        textStyle: text.labelLarge?.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    dialogTheme: const DialogThemeData(backgroundColor: SajuColors.lacquerLift),
    expansionTileTheme: const ExpansionTileThemeData(
      iconColor: SajuColors.gold,
      collapsedIconColor: SajuColors.inkSoft,
      textColor: SajuColors.ink,
      collapsedTextColor: SajuColors.ink,
      shape: Border(),
      collapsedShape: Border(),
    ),
  );
}

/// 금분 선을 두른 흑칠 판.
BoxDecoration lacquerPanel({bool emphasized = false}) => BoxDecoration(
  color: SajuColors.lacquerLift,
  borderRadius: BorderRadius.circular(6),
  border: Border.all(
    color: SajuColors.gold.withValues(alpha: emphasized ? 0.9 : 0.32),
    width: emphasized ? 1.5 : 1,
  ),
);
