import 'package:flutter/material.dart';

import '../saju.dart';
import '../saju_text.dart';
import 'saju_style.dart';

/// 홈에 놓는 사주 들머리. 생년월일을 넣었으면 일간과 오늘의 일진을 보여 준다.
class SajuHomeCard extends StatelessWidget {
  const SajuHomeCard({
    super.key,
    required this.profile,
    required this.onTap,
    this.now,
  });

  final SajuProfile? profile;
  final VoidCallback? onTap;

  /// 오늘 (테스트용).
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final chart = p == null ? null : computeSaju(p);
    return Theme(
      data: sajuTheme(),
      child: Builder(
        builder: (context) {
          final theme = Theme.of(context);
          final List<Widget> lines;
          final Widget mark;
          if (chart == null) {
            mark = Text(
              '四柱',
              textScaler: TextScaler.noScaling,
              style: hanjaStyle(22, color: SajuColors.gold),
            );
            lines = [
              Text(
                '사주',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '생년월일을 넣으면 네 기둥과 오늘의 운을 풀어 드려요',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: SajuColors.inkSoft,
                ),
              ),
            ];
          } else {
            final today = fortunesAt(chart, now ?? DateTime.now()).last; // 일진
            mark = Text(
              chart.dayMaster.hanja,
              textScaler: TextScaler.noScaling,
              style: hanjaStyle(
                44,
                foreground: pearlPaint(const Rect.fromLTWH(0, 0, 44, 48), 0.12),
              ),
            );
            lines = [
              Text(
                '나의 사주, ${dayMasterTexts[chart.dayMaster]!.symbol}의 기운',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '오늘은 ${today.ganji.label}일, ${godThemes[today.stemGod]!.keyword}의 날',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: SajuColors.inkSoft,
                ),
              ),
            ];
          }
          return Material(
            color: SajuColors.lacquer,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: SajuColors.gold.withValues(alpha: 0.55)),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 10, 16),
                child: Row(
                  children: [
                    SizedBox(width: 56, child: Center(child: mark)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: lines,
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: SajuColors.gold),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
