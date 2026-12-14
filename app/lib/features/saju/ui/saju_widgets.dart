import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../ganji.dart';
import '../saju.dart';
import 'saju_style.dart';

// 사주 화면의 부품.

/// 움직임을 줄이라는 기기 설정을 따른다.
bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// 흑칠 바탕에 금분이 드문드문 반짝인다.
class LacquerBackground extends StatelessWidget {
  const LacquerBackground({
    super.key,
    required this.shimmer,
    required this.child,
  });

  final Animation<double> shimmer;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.75),
            radius: 1.2,
            colors: [Color(0xFF241517), SajuColors.lacquer],
          ),
        ),
      ),
      RepaintBoundary(child: CustomPaint(painter: _GoldDustPainter(shimmer))),
      child,
    ],
  );
}

class _GoldDustPainter extends CustomPainter {
  _GoldDustPainter(this.shimmer) : super(repaint: shimmer);

  final Animation<double> shimmer;

  static final _specks = () {
    final r = math.Random(60);
    return [
      for (var i = 0; i < 64; i++)
        (
          x: r.nextDouble(),
          y: r.nextDouble(),
          size: 0.5 + r.nextDouble() * 1.1,
          phase: r.nextDouble(),
          beats: 1 + r.nextInt(3),
        ),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final s in _specks) {
      final wave = math.sin(2 * math.pi * (shimmer.value * s.beats + s.phase));
      paint.color = SajuColors.gold.withValues(
        alpha: 0.10 + 0.22 * (0.5 + 0.5 * wave),
      );
      canvas.drawCircle(
        Offset(s.x * size.width, s.y * size.height),
        s.size,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_GoldDustPainter old) => false;
}

/// 구획의 제목. [term]은 그 구획을 가리키는 명리 용어(한자)다.
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.term});

  final String title;
  final String? term;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 40, bottom: 12),
    child: Text.rich(
      TextSpan(
        // 빈칸은 본문 글꼴로 둔다. 한자 글꼴에는 한자만 들어 있다
        text: term == null ? title : '$title  ',
        children: [
          if (term != null)
            TextSpan(
              text: term,
              style: hanjaStyle(14, color: SajuColors.gold),
            ),
        ],
      ),
      style: Theme.of(
        context,
      ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    ),
  );
}

/// 자개 빛으로 그리는 한자. "나"(일간)에만 쓴다.
class PearlGlyph extends StatelessWidget {
  const PearlGlyph(
    this.text, {
    super.key,
    required this.size,
    required this.shimmer,
  });

  final String text;
  final double size;
  final Animation<double> shimmer;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: shimmer,
    builder: (_, _) => Text(
      text,
      textScaler: TextScaler.noScaling,
      style: hanjaStyle(
        size,
        foreground: pearlPaint(
          Rect.fromLTWH(0, 0, size * text.length, size * 1.1),
          shimmer.value,
        ),
      ),
    ),
  );
}

/// 오방색으로 그리는 한자.
class ElementGlyph extends StatelessWidget {
  const ElementGlyph(this.text, this.element, {super.key, required this.size});

  final String text;
  final Ohaeng element;
  final double size;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textScaler: TextScaler.noScaling,
    style: hanjaStyle(size, color: elementColor(element)),
  );
}

/// 간지 두 글자를 세로로 쌓는다.
class GanjiStack extends StatelessWidget {
  const GanjiStack(this.ganji, {super.key, this.size = 24});

  final Ganji ganji;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: ganji.label,
    child: ExcludeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ElementGlyph(ganji.stem.hanja, ganji.stem.element, size: size),
          ElementGlyph(ganji.branch.hanja, ganji.branch.element, size: size),
        ],
      ),
    ),
  );
}

/// 인주로 찍은 낙관. 두 글자는 세로로, 네 글자는 둘씩 두 줄로 새긴다.
class SealStamp extends StatelessWidget {
  const SealStamp(this.hanja, {super.key});

  final String hanja;

  @override
  Widget build(BuildContext context) {
    final style = hanjaStyle(14, color: const Color(0xFFFBEFE2));
    final chars = hanja.split('');
    Widget column(Iterable<String> cs) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final c in cs)
          Text(c, textScaler: TextScaler.noScaling, style: style),
      ],
    );
    return ExcludeSemantics(
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: SajuColors.seal,
          borderRadius: BorderRadius.circular(5),
        ),
        child: chars.length <= 2
            ? column(chars)
            // 세로쓰기: 오른쪽 줄부터 읽는다
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  column(chars.skip(2)),
                  const SizedBox(width: 2),
                  column(chars.take(2)),
                ],
              ),
      ),
    );
  }
}

/// 나와 맞는 정도를 다섯 칸의 금분 점으로 보인다.
class LevelDots extends StatelessWidget {
  const LevelDots(this.level, {super.key});

  final int level;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '다섯 가운데 $level',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Container(
            width: 9,
            height: 9,
            margin: const EdgeInsets.only(right: 5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i <= level ? SajuColors.gold : null,
              border: Border.all(
                color: SajuColors.gold.withValues(alpha: i <= level ? 1 : 0.4),
              ),
            ),
          ),
      ],
    ),
  );
}

/// 화면에 처음 나올 때 한 번 0에서 1로 자란다.
class GrowOnce extends StatefulWidget {
  const GrowOnce({super.key, required this.builder});

  final Widget Function(BuildContext context, double t) builder;

  @override
  State<GrowOnce> createState() => _GrowOnceState();
}

class _GrowOnceState extends State<GrowOnce>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotion(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => widget.builder(
      context,
      Curves.easeOutCubic.transform(_controller.value),
    ),
  );
}

// ── 윤도 ──────────────────────────────────────────────────────────

/// 윤도(輪圖): 지지와 천간을 두 바퀴로 새긴 나침반.
///
/// 처음 열면 두 바퀴가 반대로 돌다가 내 일주가 위쪽 바늘 아래에 오도록 멈춘다.
/// 내 사주에 있는 글자는 오방색으로, 일주와 가운데의 일간은 자개 빛으로 빛난다.
class YundoCompass extends StatefulWidget {
  const YundoCompass({
    super.key,
    required this.pillars,
    required this.intro,
    required this.shimmer,
    this.onTap,
  });

  final Pillars pillars;

  /// 0 → 1: 바퀴가 돌다 멈추는 과정.
  final Animation<double> intro;
  final Animation<double> shimmer;

  /// 누르면 다시 돌린다.
  final VoidCallback? onTap;

  @override
  State<YundoCompass> createState() => _YundoCompassState();
}

class _YundoCompassState extends State<YundoCompass> {
  final _cache = <String, TextPainter>{};

  @override
  void dispose() {
    for (final tp in _cache.values) {
      tp.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.pillars;
    return Semantics(
      button: widget.onTap != null,
      label: '윤도. 일주 ${p.day.label}. 누르면 다시 돌아요.',
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AspectRatio(
          aspectRatio: 1,
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _YundoPainter(
                pillars: p,
                intro: widget.intro,
                shimmer: widget.shimmer,
                cache: _cache,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _YundoPainter extends CustomPainter {
  _YundoPainter({
    required this.pillars,
    required this.intro,
    required this.shimmer,
    required this.cache,
  }) : super(repaint: Listenable.merge([intro, shimmer]));

  final Pillars pillars;
  final Animation<double> intro;
  final Animation<double> shimmer;
  final Map<String, TextPainter> cache;

  TextPainter _glyph(String ch, double size, Color color) {
    final key = '$ch|${size.toStringAsFixed(1)}|${color.toARGB32()}';
    return cache[key] ??= TextPainter(
      text: TextSpan(
        text: ch,
        style: hanjaStyle(size, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final settle = Curves.easeOutQuart.transform(intro.value);
    final appear = Curves.easeOut.transform((intro.value * 3).clamp(0.0, 1.0));
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = SajuColors.gold.withValues(alpha: 0.5 * appear);

    // 가운데의 빛: 일간의 오방색
    final dm = pillars.day.stem;
    final breath = 1 + 0.05 * math.sin(2 * math.pi * shimmer.value * 2);
    final glowRadius = r * 0.62 * breath;
    canvas.drawCircle(
      c,
      glowRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            elementColor(dm.element).withValues(alpha: 0.34 * appear),
            elementColor(dm.element).withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: glowRadius)),
    );

    // 틀과 눈금 (60갑자를 뜻하는 예순 칸)
    for (final k in [0.995, 0.90, 0.655, 0.43]) {
      canvas.drawCircle(c, r * k, line);
    }
    final tick = Paint()
      ..strokeWidth = 1
      ..color = SajuColors.gold.withValues(alpha: 0.42 * appear);
    for (var i = 0; i < 60; i++) {
      final a = 2 * math.pi * i / 60;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        c + dir * (r * (i % 5 == 0 ? 0.925 : 0.955)),
        c + dir * (r * 0.995),
        tick,
      );
    }

    final t = shimmer.value;
    final marked = <Object, Ohaeng>{
      for (final pos in pillars.positions) ...{
        pillars.at(pos)!.stem: pillars.at(pos)!.stem.element,
        pillars.at(pos)!.branch: pillars.at(pos)!.branch.element,
      },
    };

    void ring({
      required List<Object> items,
      required String Function(Object) hanjaOf,
      required Object target,
      required double radius,
      required double glyphSize,
      required double spin,
    }) {
      final n = items.length;
      final targetIndex = items.indexOf(target);
      for (var i = 0; i < n; i++) {
        final item = items[i];
        final angle = -math.pi / 2 + (i - targetIndex) * 2 * math.pi / n + spin;
        final pos = c + Offset(math.cos(angle), math.sin(angle)) * radius;
        final TextPainter tp;
        var own = false;
        if (item == target) {
          // 일주: 자개. 빛이 돌아야 해서 그릴 때마다 새로 만든다
          own = true;
          final big = glyphSize * 1.18;
          tp = TextPainter(
            text: TextSpan(
              text: hanjaOf(item),
              style: hanjaStyle(
                big,
                foreground: pearlPaint(Rect.fromLTWH(0, 0, big, big * 1.1), t),
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
        } else {
          final e = marked[item];
          tp = _glyph(
            hanjaOf(item),
            glyphSize,
            e != null
                ? elementColor(e)
                : SajuColors.ink.withValues(alpha: 0.26),
          );
        }
        canvas.save();
        canvas.translate(pos.dx, pos.dy);
        canvas.rotate(angle + math.pi / 2); // 글자의 머리가 바깥을 향한다
        if (appear < 1) {
          canvas.saveLayer(
            Rect.fromCenter(
              center: Offset.zero,
              width: tp.width + 4,
              height: tp.height + 4,
            ),
            Paint()..color = Colors.white.withValues(alpha: appear),
          );
        }
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        if (appear < 1) canvas.restore();
        canvas.restore();
        if (own) tp.dispose();
      }
    }

    ring(
      items: Branch.values,
      hanjaOf: (b) => (b as Branch).hanja,
      target: pillars.day.branch,
      radius: r * 0.775,
      glyphSize: r * 0.145,
      spin: (1 - settle) * 2 * math.pi * 1.25,
    );
    ring(
      items: Stem.values,
      hanjaOf: (s) => (s as Stem).hanja,
      target: dm,
      radius: r * 0.545,
      glyphSize: r * 0.135,
      spin: -(1 - settle) * 2 * math.pi * 1.75,
    );

    // 바늘: 일주가 멈추는 자리
    final needle = Path()
      ..moveTo(c.dx, c.dy - r * 0.9)
      ..lineTo(c.dx - r * 0.028, c.dy - r * 1.0)
      ..lineTo(c.dx + r * 0.028, c.dy - r * 1.0)
      ..close();
    canvas.drawPath(
      needle,
      Paint()..color = SajuColors.gold.withValues(alpha: appear),
    );

    // 가운데: 일간
    final centerSize = r * 0.46;
    final center = TextPainter(
      text: TextSpan(
        text: dm.hanja,
        style: hanjaStyle(
          centerSize,
          foreground: pearlPaint(
            Rect.fromLTWH(0, 0, centerSize, centerSize * 1.1),
            t,
          ),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final scale = 0.7 + 0.3 * settle;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(scale);
    if (appear < 1) {
      canvas.saveLayer(
        Rect.fromCenter(
          center: Offset.zero,
          width: center.width + 8,
          height: center.height + 8,
        ),
        Paint()..color = Colors.white.withValues(alpha: appear),
      );
    }
    center.paint(canvas, Offset(-center.width / 2, -center.height / 2));
    if (appear < 1) canvas.restore();
    canvas.restore();
    center.dispose();
  }

  @override
  bool shouldRepaint(_YundoPainter old) => old.pillars != pillars;
}

// ── 네 기둥 ───────────────────────────────────────────────────────

/// 네 기둥을 주련(柱聯: 기둥에 거는 세로 현판) 네 장으로 보인다.
/// 전통 표기대로 오른쪽부터 년·월·일·시 순이다.
class PillarBoards extends StatelessWidget {
  const PillarBoards({
    super.key,
    required this.chart,
    required this.intro,
    required this.shimmer,
  });

  final SajuChart chart;
  final Animation<double> intro;
  final Animation<double> shimmer;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, pos) in PillarPos.values.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _Drop(
              intro: intro,
              order: PillarPos.values.length - 1 - i, // 년주부터 내려온다
              child: _Board(chart: chart, pos: pos, shimmer: shimmer),
            ),
          ),
        ],
      ],
    ),
  );
}

/// 윤도가 멈출 즈음 위에서 차례로 내려앉는다.
class _Drop extends StatelessWidget {
  const _Drop({required this.intro, required this.order, required this.child});

  final Animation<double> intro;
  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final start = 0.5 + 0.09 * order;
    final curve = CurvedAnimation(
      parent: intro,
      curve: Interval(
        start,
        math.min(1.0, start + 0.24),
        curve: Curves.easeOutCubic,
      ),
    );
    return AnimatedBuilder(
      animation: curve,
      child: child,
      builder: (_, child) => Opacity(
        opacity: curve.value,
        child: Transform.translate(
          offset: Offset(0, -22 * (1 - curve.value)),
          child: child,
        ),
      ),
    );
  }
}

class _Board extends StatelessWidget {
  const _Board({required this.chart, required this.pos, required this.shimmer});

  final SajuChart chart;
  final PillarPos pos;
  final Animation<double> shimmer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final caption = theme.textTheme.labelMedium!;
    final g = chart.pillars.at(pos);
    final isDay = pos == PillarPos.day;

    Widget fit(String text, TextStyle style) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text, maxLines: 1, style: style),
    );

    final List<Widget> body;
    if (g == null) {
      body = [
        fit(pos.label, caption.copyWith(color: SajuColors.gold)),
        const SizedBox(height: 24),
        Text(
          '?',
          textScaler: TextScaler.noScaling,
          style: hanjaStyle(40, color: SajuColors.inkFaint),
        ),
        const SizedBox(height: 12),
        Text(
          '태어난 시각을\n넣으면 보여요',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
      ];
    } else {
      final stemGod = chart.stemGod(pos);
      body = [
        fit(pos.label, caption.copyWith(color: SajuColors.gold)),
        const SizedBox(height: 8),
        fit(
          isDay ? '나' : stemGod!.label,
          caption.copyWith(color: SajuColors.inkSoft),
        ),
        isDay
            ? PearlGlyph(g.stem.hanja, size: 44, shimmer: shimmer)
            : ElementGlyph(g.stem.hanja, g.stem.element, size: 44),
        fit(
          '${g.stem.label}${g.stem.element.label}',
          caption.copyWith(color: SajuColors.inkFaint),
        ),
        const SizedBox(height: 10),
        ElementGlyph(g.branch.hanja, g.branch.element, size: 44),
        fit(
          '${g.branch.label}${g.branch.element.label}',
          caption.copyWith(color: SajuColors.inkFaint),
        ),
        fit(
          chart.branchGod(pos)!.label,
          caption.copyWith(color: SajuColors.inkSoft),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Divider(),
        ),
        fit(
          chart.stage(pos)!.label,
          caption.copyWith(color: SajuColors.inkSoft),
        ),
        const SizedBox(height: 2),
        Text(
          g.branch.hidden.map((s) => s.hanja).join(),
          textScaler: TextScaler.noScaling,
          style: hanjaStyle(13, color: SajuColors.inkFaint),
        ),
      ];
    }

    return Semantics(
      label: g == null
          ? '${pos.label} 모름'
          : '${pos.label} ${g.label}${isDay ? ', 일간 ${g.stem.label}' : ''}',
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 10),
        decoration: lacquerPanel(emphasized: isDay),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: body,
        ),
      ),
    );
  }
}

// ── 오방 오행도 ───────────────────────────────────────────────────

/// 오행을 오방(五方)의 자리에 놓는다: 위가 남쪽(화), 아래가 북쪽(수),
/// 왼쪽이 동쪽(목), 오른쪽이 서쪽(금), 가운데가 토. 원의 크기가 글자 수다.
class ObangChart extends StatelessWidget {
  const ObangChart({super.key, required this.chart, required this.shimmer});

  final SajuChart chart;
  final Animation<double> shimmer;

  @override
  Widget build(BuildContext context) {
    final c = chart;
    return Semantics(
      label: [
        for (final e in Ohaeng.values) '${e.label} ${c.elements[e]}개',
      ].join(', '),
      child: GrowOnce(
        builder: (context, grow) => SizedBox(
          height: 290,
          child: CustomPaint(
            size: Size.infinite,
            painter: _ObangPainter(
              counts: c.elements,
              self: c.dayMaster.element,
              helpful: c.helpful,
              grow: grow,
              shimmer: shimmer,
            ),
          ),
        ),
      ),
    );
  }
}

class _ObangPainter extends CustomPainter {
  _ObangPainter({
    required this.counts,
    required this.self,
    required this.helpful,
    required this.grow,
    required this.shimmer,
  }) : super(repaint: shimmer);

  final Map<Ohaeng, int> counts;
  final Ohaeng self;
  final Ohaeng helpful;
  final double grow;
  final Animation<double> shimmer;

  double _radius(Ohaeng e) =>
      math.min(46.0, 15.0 + 6.5 * counts[e]!) * (0.4 + 0.6 * grow);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final d = math.min(size.width / 2 - 50, size.height / 2 - 50);
    final at = <Ohaeng, Offset>{
      Ohaeng.wood: c + Offset(-d, 0),
      Ohaeng.fire: c + Offset(0, -d),
      Ohaeng.earth: c,
      Ohaeng.metal: c + Offset(d, 0),
      Ohaeng.water: c + Offset(0, d),
    };

    // 상생의 길: 목 → 화 → 토 → 금 → 수 → 목
    final flow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = SajuColors.gold.withValues(alpha: 0.38);
    final legs = <(Offset, Offset)>[];
    for (final e in Ohaeng.values) {
      final from = at[e]!, to = at[e.generates]!;
      final dir = (to - from) / (to - from).distance;
      final a = from + dir * (_radius(e) + 6);
      final b = to - dir * (_radius(e.generates) + 9);
      if ((b - a).dx * dir.dx + (b - a).dy * dir.dy <= 4) continue;
      legs.add((a, b));
      canvas.drawLine(a, b, flow);
      // 화살촉
      final n = Offset(-dir.dy, dir.dx);
      canvas.drawPath(
        Path()
          ..moveTo(b.dx, b.dy)
          ..lineTo(
            b.dx - dir.dx * 7 + n.dx * 3.5,
            b.dy - dir.dy * 7 + n.dy * 3.5,
          )
          ..lineTo(
            b.dx - dir.dx * 7 - n.dx * 3.5,
            b.dy - dir.dy * 7 - n.dy * 3.5,
          )
          ..close(),
        Paint()..color = SajuColors.gold.withValues(alpha: 0.6),
      );
    }
    // 길을 따라 도는 빛 한 점
    if (legs.isNotEmpty && grow >= 1) {
      final u = shimmer.value * legs.length;
      final (a, b) = legs[u.floor() % legs.length];
      final p = Offset.lerp(a, b, u - u.floor())!;
      canvas.drawCircle(
        p,
        5,
        Paint()..color = SajuColors.pearl[3].withValues(alpha: 0.22),
      );
      canvas.drawCircle(p, 2, Paint()..color = SajuColors.pearl[3]);
    }

    for (final e in Ohaeng.values) {
      final center = at[e]!;
      final radius = _radius(e);
      final count = counts[e]!;
      final color = elementColor(e);
      if (count == 0) {
        // 글자로 드러나지 않은 기운: 빈 테두리
        canvas.drawCircle(
          center,
          radius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = color.withValues(alpha: 0.75),
        );
      } else {
        canvas.drawCircle(center, radius, Paint()..color = color);
      }
      if (e == self) {
        canvas.drawCircle(
          center,
          radius + 4.5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..shader = SweepGradient(
              colors: SajuColors.pearl,
              transform: GradientRotation(2 * math.pi * shimmer.value),
            ).createShader(Rect.fromCircle(center: center, radius: radius + 5)),
        );
      }
      if (e == helpful) {
        _dashedCircle(canvas, center, radius + (e == self ? 10 : 6));
      }

      final glyph = TextPainter(
        text: TextSpan(
          text: e.hanja,
          style: hanjaStyle(
            (radius * 0.82).clamp(13.0, 30.0),
            color: count == 0 ? color : onElementColor(e),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final showCount = count > 0 && radius >= 24;
      final number = TextPainter(
        text: TextSpan(
          text: '$count',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: onElementColor(e).withValues(alpha: 0.85),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final total = glyph.height + (showCount ? number.height - 4 : 0);
      glyph.paint(
        canvas,
        Offset(center.dx - glyph.width / 2, center.dy - total / 2),
      );
      if (showCount) {
        number.paint(
          canvas,
          Offset(
            center.dx - number.width / 2,
            center.dy - total / 2 + glyph.height - 4,
          ),
        );
      }
      glyph.dispose();
      number.dispose();
    }
  }

  void _dashedCircle(Canvas canvas, Offset center, double radius) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = SajuColors.gold;
    const dashes = 18;
    final rect = Rect.fromCircle(center: center, radius: radius);
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(
        rect,
        2 * math.pi * i / dashes,
        math.pi / dashes * 1.1,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ObangPainter old) =>
      old.grow != grow ||
      old.counts != counts ||
      old.self != self ||
      old.helpful != helpful;
}

// ── 십성 갈래의 비중 ──────────────────────────────────────────────

/// 십성 다섯 갈래의 비중을 막대로 보인다. 막대의 색은 그 갈래의 오행이다.
class GroupBars extends StatelessWidget {
  const GroupBars({super.key, required this.chart});

  final SajuChart chart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = chart;
    final top = c.groups.values.fold(0.0, math.max);
    final scale = math.max(40.0, top);
    return GrowOnce(
      builder: (context, grow) => Column(
        children: [
          for (final g in TenGodGroup.values)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        g.label,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: c.groups[g] == top
                              ? FontWeight.w800
                              : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          g.meaning,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${c.groups[g]!.round()}%',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: SajuColors.inkSoft,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: Stack(
                      children: [
                        Container(height: 8, color: SajuColors.lacquerEdge),
                        FractionallySizedBox(
                          widthFactor: (c.groups[g]! / scale * grow).clamp(
                            0.0,
                            1.0,
                          ),
                          child: Container(
                            height: 8,
                            color: elementColor(elementOfGroup(c.dayMaster, g)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
