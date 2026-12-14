import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../physiognomy/innate.dart' show FaceType;
import '../ganji.dart';
import '../profile_store.dart';
import '../saju.dart';
import '../saju_text.dart';
import 'saju_input_screen.dart';
import 'saju_style.dart';
import 'saju_widgets.dart';

/// 사주를 연다. 넣어 둔 생년월일이 없으면 먼저 묻는다.
Future<void> openSaju(
  BuildContext context, {
  required SajuProfileStore profiles,
  Future<FaceType?> Function()? loadFaceType,
  bool faceComingSoon = false,
}) async {
  var profile = await profiles.load();
  if (!context.mounted) return;
  profile ??= await Navigator.of(context).push<SajuProfile>(
    MaterialPageRoute(builder: (_) => SajuInputScreen(profiles: profiles)),
  );
  if (profile == null || !context.mounted) return;
  final shown = profile;
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => SajuScreen(
        profiles: profiles,
        profile: shown,
        loadFaceType: loadFaceType,
        faceComingSoon: faceComingSoon,
      ),
    ),
  );
}

/// 사주 풀이 화면.
class SajuScreen extends StatefulWidget {
  const SajuScreen({
    super.key,
    required this.profiles,
    required this.profile,
    this.loadFaceType,
    this.faceComingSoon = false,
    this.now,
  });

  final SajuProfileStore profiles;
  final SajuProfile profile;

  /// 측정으로 얻은 얼굴형을 읽어 온다 (관상과 함께 풀 때).
  final Future<FaceType?> Function()? loadFaceType;

  /// 얼굴 측정이 없는 곳(웹)인지. 관상 자리에 준비 중이라고 알린다.
  final bool faceComingSoon;

  /// 운을 볼 기준 시각 (테스트용). 없으면 지금.
  final DateTime? now;

  @override
  State<SajuScreen> createState() => _SajuScreenState();
}

class _SajuScreenState extends State<SajuScreen> with TickerProviderStateMixin {
  late final _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3000),
  );
  late final _shimmer = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );
  bool _started = false;

  /// 맨 위의 들머리에서 맨 아래 "대가의 다른 관점"으로 내려갈 때 쓴다.
  final _scroll = ScrollController();
  final _masterKey = GlobalKey();

  late SajuProfile _profile = widget.profile;
  late SajuChart? _chart = computeSaju(_profile);
  FaceType? _face;

  @override
  void initState() {
    super.initState();
    _loadFace();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotion(context)) {
      _intro.value = 1;
    } else {
      _intro.forward();
      _shimmer.repeat();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _scroll.dispose();
    _shimmer.dispose();
    super.dispose();
  }

  Future<void> _loadFace() async {
    final load = widget.loadFaceType;
    if (load == null) return;
    try {
      final face = await load();
      if (mounted) setState(() => _face = face);
    } on Object {
      // 얼굴형을 읽지 못하면 관상 결합 없이 보여 준다
    }
  }

  void _spin() {
    if (reduceMotion(context)) return;
    _intro.forward(from: 0);
  }

  Future<void> _edit() async {
    final changed = await Navigator.of(context).push<SajuProfile>(
      MaterialPageRoute(
        builder: (_) =>
            SajuInputScreen(profiles: widget.profiles, initial: _profile),
      ),
    );
    if (changed == null || !mounted) return;
    setState(() {
      _profile = changed;
      _chart = computeSaju(changed);
    });
    _spin();
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('생년월일을 지울까요?'),
        content: const Text('이 기기에 저장된 생년월일과 계산 설정이 지워져요.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('그대로 두기'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('지우기'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await widget.profiles.clear();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: sajuTheme(),
    child: Builder(builder: _scaffold),
  );

  Widget _scaffold(BuildContext context) {
    final chart = _chart;
    return Scaffold(
      appBar: AppBar(
        title: const Text('사주'),
        actions: [
          IconButton(
            tooltip: '생년월일 고치기',
            icon: const Icon(Icons.edit_outlined),
            onPressed: _edit,
          ),
          IconButton(
            tooltip: '생년월일 지우기',
            icon: const Icon(Icons.delete_outline),
            onPressed: _delete,
          ),
        ],
      ),
      body: LacquerBackground(
        shimmer: _shimmer,
        child: chart == null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        '저장된 생년월일로는 사주를 세울 수 없어요. 날짜를 다시 넣어 주세요.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _edit,
                        child: const Text('생년월일 고치기'),
                      ),
                    ],
                  ),
                ),
              )
            : LayoutBuilder(
                builder: (context, box) {
                  // 넓은 화면(웹)에서는 가운데 한 단으로 모은다
                  final side = math.max(20.0, (box.maxWidth - 560) / 2);
                  return ListView(
                    controller: _scroll,
                    padding: EdgeInsets.fromLTRB(side, 4, side, 40),
                    children: _sections(context, chart),
                  );
                },
              ),
      ),
    );
  }

  List<Widget> _sections(BuildContext context, SajuChart c) {
    final theme = Theme.of(context);
    final now = widget.now ?? DateTime.now();
    final fortunes = fortunesAt(c, now);
    return [
      // ── 오늘의 운세 ──
      _today(theme, c, fortunes.last, now),
      const SizedBox(height: 10),
      _masterTeaser(theme),
      const SizedBox(height: 28),

      // ── 윤도와 일간 ──
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: YundoCompass(
            pillars: c.pillars,
            intro: _intro,
            shimmer: _shimmer,
            onTap: _spin,
          ),
        ),
      ),
      const SizedBox(height: 20),
      Text(
        '${dayMasterTexts[c.dayMaster]!.symbol}의 기운',
        textAlign: TextAlign.center,
        style: theme.textTheme.headlineMedium?.copyWith(
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 6),
      Text(
        '일간 ${c.dayMaster.label}${c.dayMaster.element.label}'
        '(${c.dayMaster.hanja}${c.dayMaster.element.hanja}), '
        '일주 ${c.pillars.day.label}',
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyLarge?.copyWith(color: SajuColors.inkSoft),
      ),
      const SizedBox(height: 2),
      Text(
        _birthLine(c),
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(color: SajuColors.inkFaint),
      ),
      if (c.notes.isNotEmpty) ...[const SizedBox(height: 20), _notes(theme, c)],

      // ── 네 기둥 ──
      const SectionHeading('네 기둥', term: '四柱'),
      PillarBoards(chart: c, intro: _intro, shimmer: _shimmer),
      const SizedBox(height: 10),
      Text(
        '오른쪽부터 년·월·일·시의 기둥이에요. 큰 글자가 천간과 지지, 그 위아래의 작은 글자가 '
        '일간(나)에서 본 관계인 십성이에요. 맨 아래는 12운성과 지지 속에 든 천간이에요.',
        style: theme.textTheme.bodySmall,
      ),

      // ── 이번 달과 올해 ──
      const SectionHeading('이번 달과 올해의 운', term: '運'),
      _fortuneRow(theme, c, fortunes[1]),
      _fortuneRow(theme, c, fortunes[0]),

      // ── 일간 ──
      const SectionHeading('타고난 기운', term: '日干'),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PearlGlyph(c.dayMaster.hanja, size: 64, shimmer: _shimmer),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dayMasterTitle(c.dayMaster),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  dayMasterTexts[c.dayMaster]!.text,
                  style: theme.textTheme.bodyLarge,
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '${c.strength.label}  ',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: SajuColors.gold,
              ),
            ),
            TextSpan(text: strengthTexts[c.strength]),
          ],
        ),
        style: theme.textTheme.bodyLarge,
      ),

      // ── 오행 ──
      const SectionHeading('다섯 기운의 균형', term: '五行'),
      ObangChart(chart: c, shimmer: _shimmer),
      Text(
        '원의 크기가 여덟 글자 가운데 그 기운의 수예요. 자개 테두리는 나(일간), '
        '금빛 점선은 보탬이 되는 기운이에요.',
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 12),
      Text(elementBalanceText(c), style: theme.textTheme.bodyLarge),
      const SizedBox(height: 16),
      _helpful(theme, c),

      // ── 십성 ──
      const SectionHeading('열 가지 관계의 비중', term: '十星'),
      GroupBars(chart: c),
      const SizedBox(height: 8),
      () {
        final g = dominantGroup(c);
        return Text(
          '${g.label}(${g.hanja})의 비중이 가장 커요. ${groupTexts[g]}',
          style: theme.textTheme.bodyLarge,
        );
      }(),

      // ── 대운 ──
      const SectionHeading('10년마다 바뀌는 흐름', term: '大運'),
      ..._daeun(theme, c, now),

      // ── 신살 ──
      const SectionHeading('타고난 별', term: '神殺'),
      if (c.stars.isEmpty)
        Text(
          '널리 알려진 다섯 별(천을귀인·문창귀인·도화·역마·화개)은 이 사주에 없어요. '
          '별은 덤이라, 없어도 풀이의 뼈대는 그대로예요.',
          style: theme.textTheme.bodyLarge,
        )
      else
        for (final s in c.stars) _starRow(theme, s),

      // ── 합충 ──
      const SectionHeading('글자끼리의 합과 충', term: '合沖'),
      if (c.relations.isEmpty)
        Text(
          '기둥 사이에 두드러진 합이나 충이 없어요. 기운이 서로 부딪치지 않고 고르게 흐르는 편이에요.',
          style: theme.textTheme.bodyLarge,
        )
      else
        for (final r in c.relations) _relationRow(theme, r),

      // ── 잘 맞는 배우자 ──
      const SectionHeading('잘 맞는 배우자', term: '宮合'),
      for (final m in matchPoints(c))
        _glyphRow(theme, m.glyph, m.title, m.text),
      Text(kMatchNote, style: theme.textTheme.bodySmall),

      // ── 나의 낙 ──
      const SectionHeading('나의 낙', term: '樂'),
      _joy(theme, c, fortunes.last, now),

      // ── 관상 × 사주 ──
      const SectionHeading('관상과 사주', term: '觀相'),
      _face == null ? _faceMissing(theme) : _faceCombo(theme, c, _face!),

      // ── 대가의 다른 관점 (맨 아래, 가장 도드라지게) ──
      const SizedBox(height: 34),
      Padding(
        key: _masterKey,
        padding: const EdgeInsets.only(top: 14),
        child: _masterView(theme, c),
      ),

      const SizedBox(height: 28),
      const Divider(),
      _details(theme, c),
      const Divider(),
      const SizedBox(height: 16),
      Text(kSajuDisclaimer, style: theme.textTheme.bodySmall),
    ];
  }

  // ── 조각들 ──────────────────────────────────────────────────────

  String _birthLine(SajuChart c) {
    final p = c.profile;
    final s = c.solar;
    final time = p.minuteOfDay == null
        ? '시각 모름'
        : '${_two(p.minuteOfDay! ~/ 60)}:${_two(p.minuteOfDay! % 60)}';
    final solar = '${s.year}년 ${s.month}월 ${s.day}일';
    if (p.lunar) {
      return '음력 ${p.year}년 ${p.leapMonth ? '윤' : ''}${p.month}월 ${p.day}일 '
          '(양력 $solar) $time';
    }
    final l = c.lunar;
    return '$solar $time'
        '${l == null ? '' : ' (음력 ${l.leap ? '윤' : ''}${l.month}월 ${l.day}일)'}';
  }

  Widget _notes(ThemeData theme, SajuChart c) => Container(
    padding: const EdgeInsets.all(14),
    decoration: lacquerPanel(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '알아 둘 점',
          style: theme.textTheme.labelLarge?.copyWith(color: SajuColors.gold),
        ),
        for (final n in c.notes)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              n,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: SajuColors.inkSoft,
              ),
            ),
          ),
      ],
    ),
  );

  /// 오늘의 운세: 오늘의 일진을 일간(나)에 비춰 푼다. 화면 맨 위에 둔다.
  Widget _today(ThemeData theme, SajuChart c, Fortune f, DateTime now) {
    const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
    final lines = fortuneLines(f, c);
    Widget item(String label, String value) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label  ',
              style: const TextStyle(
                color: SajuColors.gold,
                fontWeight: FontWeight.w700,
              ),
            ),
            TextSpan(text: value),
          ],
        ),
        style: theme.textTheme.bodyMedium,
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      decoration: lacquerPanel(emphasized: true),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '오늘의 운세',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: SajuColors.gold,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${now.month}월 ${now.day}일 ${weekdays[now.weekday - 1]}요일, '
                      '${f.ganji.label}일(${f.stemGod.label})',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: SajuColors.inkSoft,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${godThemes[f.stemGod]!.keyword}의 날',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              GanjiStack(f.ganji, size: 36),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            children: [
              LevelDots(f.level),
              Text(
                '나와 ${fortuneLevelLabels[f.level]} 날',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: SajuColors.inkSoft,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(lines.first, style: theme.textTheme.bodyLarge),
          for (final line in lines.skip(1))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(line, style: theme.textTheme.bodyMedium),
            ),
          const SizedBox(height: 4),
          item('힘이 실리는 쪽', groupFocus[f.stemGod.group]!),
          item('해 보면 좋은 일', godTips[f.stemGod]!),
          item('오늘의 낙', joyOfDay(f, now)),
        ],
      ),
    );
  }

  /// 맨 위에서 "대가의 다른 관점"으로 바로 내려가는 들머리.
  Widget _masterTeaser(ThemeData theme) => Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: _toMasterView,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: SajuColors.gold.withValues(alpha: 0.7)),
          color: SajuColors.gold.withValues(alpha: 0.08),
        ),
        child: Row(
          children: [
            ExcludeSemantics(
              child: Text(
                '抑扶',
                textScaler: TextScaler.noScaling,
                style: hanjaStyle(16, color: SajuColors.gold),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '대가의 다른 관점 바로 보기',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const Icon(Icons.south, size: 18, color: SajuColors.gold),
          ],
        ),
      ),
    ),
  );

  /// 목록은 보이는 만큼만 만들어지므로, 끝까지 내려간 다음 구획의 머리에 맞춘다.
  Future<void> _toMasterView() async {
    final still = reduceMotion(context);
    for (var i = 0; i < 10 && _masterKey.currentContext == null; i++) {
      final end = _scroll.position.maxScrollExtent;
      if (still) {
        _scroll.jumpTo(end);
        await WidgetsBinding.instance.endOfFrame;
      } else {
        await _scroll.animateTo(
          end,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeInOut,
        );
      }
      if (!mounted) return;
    }
    final target = _masterKey.currentContext;
    if (target == null || !target.mounted) return;
    await Scrollable.ensureVisible(
      target,
      duration: still ? Duration.zero : const Duration(milliseconds: 320),
      curve: Curves.easeOut,
      // 구획이 화면보다 길어서, 머리를 화면 위에 맞춘다
      alignment: 0,
    );
  }

  /// 한자 한 글자를 곁에 두는 풀이 한 줄 (잘 맞는 배우자).
  Widget _glyphRow(ThemeData theme, String glyph, String title, String text) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 44,
              child: ExcludeSemantics(
                child: Text(
                  glyph,
                  textScaler: TextScaler.noScaling,
                  textAlign: TextAlign.center,
                  style: hanjaStyle(22, color: SajuColors.gold),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(text, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      );

  /// 나의 낙: 무엇을 할 때 즐거운 사람인가, 그리고 오늘의 낙 하나.
  Widget _joy(ThemeData theme, SajuChart c, Fortune today, DateTime now) {
    final e = joyElement(c);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 44,
              child: Center(
                child: ExcludeSemantics(
                  child: ElementGlyph(e.hanja, e, size: 30),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(child: Text(joyRoot(c), style: theme.textTheme.bodyLarge)),
          ],
        ),
        const SizedBox(height: 10),
        Text(joyAmount(c), style: theme.textTheme.bodyMedium),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          decoration: lacquerPanel(emphasized: true),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '오늘의 낙',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: SajuColors.gold,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                joyOfDay(today, now),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '오늘의 기운(${today.stemGod.label})에 맞춘 작은 즐거움이에요. 날마다 바뀌어요.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 대가의 다른 관점: 풀이의 맺음. 금테 현판처럼 가장 도드라지게 둔다.
  /// 세 가지 눈(억부·조후·격국)과 두 가지 면(겸손하게 쓸 면, 보완할 면).
  Widget _masterView(ThemeData theme, SajuChart c) {
    final v = masterView(c);

    Widget lens(Lens l) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 46,
            child: ExcludeSemantics(
              child: Text(
                l.hanja,
                textScaler: TextScaler.noScaling,
                style: hanjaStyle(17, color: SajuColors.gold),
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${l.name}의 눈, ${l.looks}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: SajuColors.inkSoft,
                  ),
                ),
                Text(
                  l.headline,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(l.text, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );

    Widget side({
      required String glyph,
      required String title,
      required String how,
      required String label,
      required Color accent,
      required Color onAccent,
      required List<MasterPoint> points,
    }) => ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 14, 14, 14),
        decoration: BoxDecoration(
          color: SajuColors.lacquer.withValues(alpha: 0.6),
          border: Border(left: BorderSide(color: accent, width: 4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ExcludeSemantics(
                  child: Text(
                    glyph,
                    textScaler: TextScaler.noScaling,
                    style: hanjaStyle(32, color: accent),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        how,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: SajuColors.inkSoft,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            for (final p in points) ...[
              const Divider(height: 24),
              Text(p.point, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text(
                      label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: onAccent,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(p.response, style: theme.textTheme.bodyMedium),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: SajuColors.gold, width: 1.5),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF33250F), SajuColors.lacquerLift],
          stops: [0, 0.3],
        ),
        boxShadow: [
          BoxShadow(
            color: SajuColors.gold.withValues(alpha: 0.22),
            blurRadius: 28,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: Text(
                  '抑扶',
                  textScaler: TextScaler.noScaling,
                  style: hanjaStyle(30, color: SajuColors.gold),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        '대가의 다른 관점',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: SajuColors.gold,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      '같은 사주, 세 가지 눈과 두 가지 면',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: SajuColors.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(kLensIntro, style: theme.textTheme.bodyMedium),
          for (final l in lensesOf(c)) lens(l),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: SajuColors.gold.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(lensVerdict(c), style: theme.textTheme.bodyLarge),
          ),
          const SizedBox(height: 22),
          Text(kMasterViewIntro, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 14),
          side(
            glyph: '抑',
            title: '긍정적인 면',
            how: '겸손하게 쓰기',
            label: '겸손',
            accent: SajuColors.gold,
            onAccent: SajuColors.lacquer,
            points: v.bright,
          ),
          // 두 면을 마주 세운다
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                const Expanded(child: Divider()),
                Container(
                  width: 34,
                  height: 34,
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: SajuColors.gold),
                  ),
                  child: ExcludeSemantics(
                    child: Text(
                      '對',
                      textScaler: TextScaler.noScaling,
                      style: hanjaStyle(16, color: SajuColors.gold),
                    ),
                  ),
                ),
                const Expanded(child: Divider()),
              ],
            ),
          ),
          side(
            glyph: '扶',
            title: '부정적인 면',
            how: '보완해서 쓰기',
            label: '보완',
            accent: SajuColors.seal,
            onAccent: SajuColors.ink,
            points: v.shadow,
          ),
        ],
      ),
    );
  }

  Widget _fortuneRow(ThemeData theme, SajuChart c, Fortune f) {
    final unit = switch (f.scope) {
      FortuneScope.year => '년',
      FortuneScope.month => '월',
      FortuneScope.day => '일',
    };
    final noun = switch (f.scope) {
      FortuneScope.year => '해',
      FortuneScope.month => '달',
      FortuneScope.day => '날',
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: lacquerPanel(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 40, child: GanjiStack(f.ganji, size: 28)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${f.scope.label}, ${f.ganji.label}$unit',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: SajuColors.gold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  fortuneHeadline(f),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 4,
                  children: [
                    LevelDots(f.level),
                    Text(
                      '나와 ${fortuneLevelLabels[f.level]} $noun',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: SajuColors.inkSoft,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final line in fortuneLines(f, c))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(line, style: theme.textTheme.bodyMedium),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _helpful(ThemeData theme, SajuChart c) {
    final e = c.helpful;
    final lucky = luckyOf[e]!;
    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: SajuColors.inkFaint,
              ),
            ),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: lacquerPanel(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _disc(e, 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '보탬이 되는 기운',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: SajuColors.gold,
                      ),
                    ),
                    Text(
                      '${e.label}(${e.hanja}), ${elementVirtues[e]}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${c.helpfulWhy} ${elementTips[e]}',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 10),
          row('색', lucky.colors),
          row('방향', lucky.direction),
          row('수', lucky.numbers),
          row('계절', lucky.season),
        ],
      ),
    );
  }

  Widget _disc(Ohaeng e, double size) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: elementColor(e), shape: BoxShape.circle),
    child: Text(
      e.hanja,
      textScaler: TextScaler.noScaling,
      style: hanjaStyle(size * 0.5, color: onElementColor(e)),
    ),
  );

  List<Widget> _daeun(ThemeData theme, SajuChart c, DateTime now) {
    final d = c.daeun;
    if (d == null) {
      return [
        Text(
          '대운은 성별에 따라 흐르는 방향이 달라요. 성별을 넣으면 10년 단위의 흐름을 볼 수 있어요.',
          style: theme.textTheme.bodyLarge,
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(onPressed: _edit, child: const Text('생년월일 고치기')),
        ),
      ];
    }
    final current = d.indexAt(now.toUtc());
    final first = d.periods.first.startUtc.add(const Duration(hours: 9));
    return [
      _DaeunStrip(daeun: d, current: current),
      const SizedBox(height: 12),
      Text(
        current == null
            ? '첫 대운은 ${first.year}년 ${first.month}월 무렵에 시작돼요. 그 전에는 월주의 기운으로 봐요.'
            : '지금은 ${d.periods[current].ganji.label} 대운이에요. '
                  '${daeunLine(d.periods[current])}',
        style: theme.textTheme.bodyLarge,
      ),
      const SizedBox(height: 6),
      Text(
        '${d.forward ? '순행' : '역행'}, 대운수 ${d.number}. '
        '태어난 때부터 ${d.forward ? '다음' : '지난'} 절기(${d.jeol.name})까지 '
        '${d.daysToJeol.toStringAsFixed(1)}일이고, 3일을 1년으로 쳐서 '
        '${d.startYears.toStringAsFixed(1)}년 뒤에 첫 대운이 시작돼요.',
        style: theme.textTheme.bodySmall,
      ),
    ];
  }

  Widget _starRow(ThemeData theme, Star s) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SealStamp(s.kind.hanja),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${s.kind.label}, ${s.at.map((p) => '${p.short}지').join('·')}',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(starTexts[s.kind]!, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _relationRow(ThemeData theme, Relation r) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 44,
          child: Text(
            r.chars,
            textScaler: TextScaler.noScaling,
            textAlign: TextAlign.center,
            style: hanjaStyle(
              r.chars.length > 2 ? 14 : 20,
              color: SajuColors.gold,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                r.kind.label,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(relationText(r), style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _faceMissing(ThemeData theme) => Text(
    widget.faceComingSoon
        ? '관상은 휴대폰 앱으로 준비 중이에요. 앱에서 얼굴을 재면 얼굴형의 오행과 사주를 함께 풀어 드려요.'
        : '아직 얼굴형을 잰 기록이 없어요. 홈에서 한 번 측정하면 얼굴형의 오행과 사주를 함께 풀어 드려요.',
    style: theme.textTheme.bodyLarge,
  );

  Widget _faceCombo(ThemeData theme, SajuChart c, FaceType type) {
    final combo = faceCombo(type, c);
    Widget labeled(Ohaeng e, String label) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _disc(e, 56),
        const SizedBox(height: 6),
        Text(label, style: theme.textTheme.bodySmall),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            labeled(combo.face, '얼굴 ${type.label}'),
            const Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: 22),
                child: Divider(indent: 12, endIndent: 12),
              ),
            ),
            labeled(c.dayMaster.element, '일간 ${c.dayMaster.label}'),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          combo.title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(combo.text, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 6),
        Text(
          '얼굴형은 "나의 관상"에서 잰 값이에요. 오늘의 기색 판정에는 사주를 쓰지 않아요.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _details(ThemeData theme, SajuChart c) {
    final p = c.profile;
    final s = c.solar;
    final l = c.lunar;
    final clock = c.clock;
    final offset = c.legal.offsetMinutes;
    String at(DateTime utc) {
      final t = utc.add(Duration(minutes: offset));
      return '${t.year}-${_two(t.month)}-${_two(t.day)} '
          '${_two(t.hour)}:${_two(t.minute)}';
    }

    final rows = <(String, String)>[
      ('양력', '${s.year}년 ${s.month}월 ${s.day}일'),
      (
        '음력',
        l == null
            ? '음력 표(1899~2049년) 밖이에요'
            : '${l.year}년 ${l.leap ? '윤' : ''}${l.month}월 ${l.day}일',
      ),
      (
        '그때의 시계',
        'UTC+${offset ~/ 60}:${_two(offset % 60)}'
            '${c.legal.dstMinutes > 0 ? ' (서머타임 포함)' : ''}',
      ),
      (
        '계산에 쓴 시각',
        clock == null
            ? '모름 (절기는 정오로 견줬어요)'
            : '${_two(clock.hour)}:${_two(clock.minute)} '
                  '${p.localMeanTime ? '(동경 127.5도 지역시)' : '(시계 시각)'}',
      ),
      ('앞의 절기', '${c.prevJeol.name} ${at(c.prevJeol.utc)}'),
      ('다음 절기', '${c.nextJeol.name} ${at(c.nextJeol.utc)}'),
      ('날이 바뀌는 때', p.lateZiSameDay ? '자정 (야자시를 따로 봄)' : '자시 (밤 11시)'),
      (
        '일간의 힘',
        '돕는 기운 ${c.support.round()}% '
            '(${kStrongAbove.round()}% 이상 신강, ${kWeakBelow.round()}% 이하 신약)',
      ),
      (
        '조후',
        '${c.johu.season.label}에 태어남'
            '${c.johu.need == null ? '' : ', ${c.johu.need!.label}(${c.johu.need!.hanja}) '
                      '${c.johu.present ? '있음' : '없음'}'}',
      ),
      (
        '격국',
        '${c.gyeokguk.name}, 월지 ${c.pillars.month.branch.hanja} 속의 '
            '${c.gyeokguk.stem.hanja}',
      ),
      ('규칙', kSajuRuleVersion),
    ];
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 12),
      title: Text('계산 근거', style: theme.textTheme.titleSmall),
      children: [
        for (final (label, value) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 112,
                  child: Text(
                    label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: SajuColors.inkFaint,
                    ),
                  ),
                ),
                Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
              ],
            ),
          ),
        const SizedBox(height: 8),
        Text(
          '해는 입춘에, 달은 절기에 바뀌는 것으로 세웠어요. 절기 시각은 천문 계산값이고 '
          '위의 시각은 태어난 때의 한국 시계 기준이에요. '
          '신강·신약, 보탬이 되는 기운, 운의 점은 자리별 가중치로 잡은 간이 규칙이에요. '
          '조후는 계절의 차고 더움만(겨울은 화, 여름은 수), 격국은 월지에서 드러난 글자와 '
          '건록·양인만 봤어요. 격의 성패와 특별한 격은 보지 않아요. '
          '명리에는 여러 유파가 있어 다른 곳의 풀이와 다를 수 있어요.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

String _two(int v) => v.toString().padLeft(2, '0');

/// 대운을 가로로 늘어놓는다. 지금의 대운이 보이게 옮겨 준다.
class _DaeunStrip extends StatefulWidget {
  const _DaeunStrip({required this.daeun, required this.current});

  final Daeun daeun;
  final int? current;

  @override
  State<_DaeunStrip> createState() => _DaeunStripState();
}

class _DaeunStripState extends State<_DaeunStrip> {
  final _currentKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _currentKey.currentContext;
      if (ctx != null && mounted) {
        Scrollable.ensureVisible(ctx, alignment: 0.5);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = widget.current;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, p) in widget.daeun.periods.indexed)
              Opacity(
                key: i == current ? _currentKey : null,
                opacity: current != null && i < current ? 0.5 : 1,
                child: Container(
                  width: 78,
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 4,
                  ),
                  decoration: lacquerPanel(emphasized: i == current),
                  child: Column(
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          i == current ? '지금 ${p.age}세~' : '${p.age}세~',
                          maxLines: 1,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: i == current
                                ? SajuColors.gold
                                : SajuColors.inkSoft,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      GanjiStack(p.ganji, size: 24),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          p.stemGod.label,
                          maxLines: 1,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: SajuColors.inkSoft,
                          ),
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${p.startUtc.add(const Duration(hours: 9)).year}년',
                          maxLines: 1,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
