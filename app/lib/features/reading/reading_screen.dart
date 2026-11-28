import 'package:flutter/material.dart';

import '../../core/reading.dart';
import '../../core/reading_store.dart';
import '../capture/capture_screen.dart';
import '../dialogue/answer.dart';
import '../dialogue/questions.dart';
import '../physiognomy/innate_screen.dart';
import '../result/result_screen.dart';
import '../timeline/slot_clock.dart';
import 'interpretation.dart';
import 'interpreter.dart';
import 'rules.dart';
import 'templates.dart' show kDisclaimer;

/// 오색 판정을 나타내는 색.
Color giColorSwatch(GiColor c) => switch (c) {
      GiColor.hwangmyeong => const Color(0xFFF2B705),
      GiColor.hong => const Color(0xFFEC7A8C),
      GiColor.jeok => const Color(0xFFD32F2F),
      GiColor.cheong => const Color(0xFF3F7CC4),
      GiColor.baek => const Color(0xFFB0BEC5),
      GiColor.am => const Color(0xFF5D4037),
      GiColor.pyeong => const Color(0xFF9E9E9E),
    };

enum _Stage { loading, asking, result, failed }

/// 오늘의 기색 화면 (설계서 7.1절 "결과").
///
/// 방금 측정한 경우([fresh]) 풀이를 보여 주기 전에 대화식 질문을 먼저 한다.
/// 지난 하루에 대한 답이 오늘 풀이에 물들지 않게 하려는 순서다 (설계서 10.1절).
class ReadingScreen extends StatefulWidget {
  const ReadingScreen({
    super.key,
    required this.store,
    required this.reading,
    required this.clock,
    this.fresh = false,
    this.stored,
  });

  final ReadingStore store;
  final Reading reading;
  final SlotClock clock;

  /// 방금 촬영한 측정인지.
  final bool fresh;

  /// 이미 저장된 풀이를 다시 볼 때.
  final Interpretation? stored;

  @override
  State<ReadingScreen> createState() => _ReadingScreenState();
}

class _ReadingScreenState extends State<ReadingScreen> {
  _Stage _stage = _Stage.loading;
  String? _error;
  Interpretation? _interpretation;
  RuleParams _params = RuleParams.defaults;

  List<Reading> _readings = const [];
  final List<Answer> _answers = [];
  List<PlannedQuestion> _plan = const [];
  int _question = 0;
  bool _busy = false;

  /// 지나간 질문과 답 (대화 기록).
  final List<(String, String)> _transcript = [];

  // 고르는 중인 답
  final Set<String> _good = {};
  final Set<String> _bad = {};
  String? _sleep;
  bool _alcohol = false;
  bool _unwell = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final stored = widget.stored;
    if (stored != null) {
      _interpretation = stored;
      _stage = _Stage.result;
      return;
    }
    try {
      final store = widget.store;
      final readings = await store.loadAll();
      final answers = await store.loadAnswers();
      final interpretations = await store.loadInterpretations();
      final params = await store.loadRuleParams();
      if (!mounted) return;
      _readings = readings;
      _answers.addAll(answers);
      _params = params;

      if (!widget.fresh) {
        Interpretation? found;
        for (final i in interpretations) {
          if (i.readingId == widget.reading.id) found = i;
        }
        setState(() {
          _interpretation = found;
          _stage = found == null ? _Stage.failed : _Stage.result;
          _error = found == null ? '이 측정에는 남겨 둔 풀이가 없어요.' : null;
        });
        return;
      }

      final plan = planQuestions(
        reading: widget.reading,
        readings: readings,
        answers: answers,
        interpretedDays: {
          for (final i in interpretations)
            if (i.stage != ReadingStage.first) i.dayKey,
        },
      );
      if (plan.isEmpty) {
        await _finish();
      } else {
        setState(() {
          _plan = plan;
          _stage = _Stage.asking;
        });
      }
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = _Stage.failed;
        _error = '풀이를 준비하지 못했어요: $e';
      });
    }
  }

  /// 답을 남기고 다음 질문으로. 마지막이면 풀이를 낸다.
  Future<void> _submit(
    Map<String, Object?> value,
    String summary, {
    bool skipped = false,
  }) async {
    if (_busy) return;
    _busy = true;
    try {
      final q = _plan[_question];
      final answer = q.answer(
        reading: widget.reading,
        askedAt: DateTime.now(),
        value: value,
        skipped: skipped,
      );
      await widget.store.addAnswer(answer);
      _answers.add(answer);
      _transcript.add((q.prompt, summary));
      if (!mounted) return;
      if (_question + 1 < _plan.length) {
        setState(() => _question++);
      } else {
        await _finish();
      }
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = _Stage.failed;
        _error = '답을 저장하지 못했어요: $e';
      });
    } finally {
      _busy = false;
    }
  }

  Future<void> _finish() async {
    // 판정은 얼굴 측정값으로만 낸다. 오늘의 상황 답변은 문장을 다듬는 데만 쓴다.
    final interpretation = interpret(
      reading: widget.reading,
      history: _readings,
      context: contextFor(widget.reading.dayKey, _answers),
      params: _params,
    );
    await widget.store.addInterpretation(interpretation);
    if (!mounted) return;
    setState(() {
      _interpretation = interpretation;
      _stage = _Stage.result;
    });
  }

  void _measureAgain() {
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
      builder: (_) => CaptureScreen(store: widget.store, clock: widget.clock),
    ));
  }

  void _openNumbers() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ResultScreen(
        store: widget.store,
        reading: widget.reading,
        clock: widget.clock,
      ),
    ));
  }

  void _openInnate() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => InnateScreen(store: widget.store),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showActions = widget.fresh && _stage == _Stage.result;
    return Scaffold(
      appBar: AppBar(
        title: Text(_stage == _Stage.asking ? '잠깐 여쭐게요' : '오늘의 기색'),
        actions: [
          IconButton(
            tooltip: '측정 수치 보기',
            icon: const Icon(Icons.analytics_outlined),
            onPressed: _openNumbers,
          ),
        ],
      ),
      body: switch (_stage) {
        _Stage.loading => const Center(child: CircularProgressIndicator()),
        _Stage.failed => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(_error ?? '풀이를 준비하지 못했어요.',
                  textAlign: TextAlign.center),
            ),
          ),
        _Stage.asking => _dialogue(theme),
        _Stage.result => _result(theme, _interpretation!),
      },
      bottomNavigationBar: showActions
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('완료'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.tonal(
                        onPressed: _measureAgain,
                        child: const Text('한 번 더 측정'),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }

  // ── 대화 ──────────────────────────────────────────────────────

  Widget _dialogue(ThemeData theme) {
    final q = _plan[_question];
    // 대화가 길어져도 지금 질문과 버튼이 늘 보이도록 아래쪽에 붙여 둔다 (reverse).
    // 내용이 짧을 때는 위에서부터 놓이게 Align으로 감싼다.
    return Align(
      alignment: Alignment.topCenter,
      child: SingleChildScrollView(
        reverse: true,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _bubble(theme,
                '풀이를 보기 전에 ${_plan.length}가지만 여쭐게요. 답은 이 기기에만 남아요.'),
            for (final (prompt, answer) in _transcript) ...[
              _bubble(theme, prompt),
              _bubble(theme, answer, mine: true),
            ],
            _bubble(theme, q.prompt),
            const SizedBox(height: 8),
            switch (q.id) {
              QuestionIds.retroRating => _ratingChoices(),
              QuestionIds.retroDomains => _domainChoices(theme),
              _ => _stateChoices(theme),
            },
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => _submit(const {}, '건너뛸게요', skipped: true),
                child: const Text('건너뛰기'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bubble(ThemeData theme, String text, {bool mine = false}) {
    final scheme = theme.colorScheme;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: const BoxConstraints(maxWidth: 320),
        decoration: BoxDecoration(
          color: mine ? scheme.primaryContainer : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          text,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: mine ? scheme.onPrimaryContainer : scheme.onSurface,
          ),
        ),
      ),
    );
  }

  Widget _ratingChoices() => Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final (score, label) in ratingOptions)
            ActionChip(
              label: Text(label),
              onPressed: () => _submit({'rating': score}, label),
            ),
        ],
      );

  Widget _domainChoices(ThemeData theme) {
    Widget row(String title, Set<String> picked) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.labelLarge),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                for (final d in Domain.values)
                  FilterChip(
                    label: Text(d.label),
                    selected: picked.contains(d.name),
                    onSelected: (v) => setState(() {
                      if (v) {
                        picked.add(d.name);
                      } else {
                        picked.remove(d.name);
                      }
                    }),
                  ),
              ],
            ),
          ],
        );

    String names(Set<String> picked) => [
          for (final d in Domain.values)
            if (picked.contains(d.name)) d.label,
        ].join(', ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        row('좋은 일이 있었던 쪽', _good),
        const SizedBox(height: 10),
        row('힘든 일이 있었던 쪽', _bad),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: () {
            final summary = _good.isEmpty && _bad.isEmpty
                ? '특별한 일은 없었어요'
                : [
                    if (_good.isNotEmpty) '좋았던 쪽: ${names(_good)}',
                    if (_bad.isNotEmpty) '힘들었던 쪽: ${names(_bad)}',
                  ].join(' · ');
            _submit({
              'good': [
                for (final d in Domain.values)
                  if (_good.contains(d.name)) d.name,
              ],
              'bad': [
                for (final d in Domain.values)
                  if (_bad.contains(d.name)) d.name,
              ],
            }, summary);
          },
          child: Text(_good.isEmpty && _bad.isEmpty ? '특별한 일 없었어요' : '다음'),
        ),
      ],
    );
  }

  Widget _stateChoices(ThemeData theme) {
    final last = _question + 1 >= _plan.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final (value, label) in sleepOptions)
              ChoiceChip(
                label: Text(label),
                selected: _sleep == value,
                onSelected: (v) => setState(() => _sleep = v ? value : null),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text('해당하면 골라 주세요', style: theme.textTheme.labelLarge),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          children: [
            FilterChip(
              label: const Text('어제 술을 마셨어요'),
              selected: _alcohol,
              onSelected: (v) => setState(() => _alcohol = v),
            ),
            FilterChip(
              label: const Text('몸이 좀 안 좋아요'),
              selected: _unwell,
              onSelected: (v) => setState(() => _unwell = v),
            ),
          ],
        ),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: () {
            String? sleepLabel;
            for (final (value, label) in sleepOptions) {
              if (value == _sleep) sleepLabel = label;
            }
            final summary = [
              ?sleepLabel,
              if (_alcohol) '어제 술을 마셨어요',
              if (_unwell) '몸이 좀 안 좋아요',
            ].join(' · ');
            _submit({
              if (_sleep != null) 'sleep': _sleep,
              'alcohol': _alcohol,
              'unwell': _unwell,
            }, summary.isEmpty ? '특별한 건 없어요' : summary);
          },
          child: Text(last ? '풀이 보기' : '다음'),
        ),
      ],
    );
  }

  // ── 풀이 ──────────────────────────────────────────────────────

  Widget _result(ThemeData theme, Interpretation it) {
    final t = it.text;
    final notable = [
      for (final p in it.palaces)
        if (p.color != GiColor.pyeong) p,
    ]..sort((a, b) => _weight(b).compareTo(_weight(a)));
    final calm = [
      for (final p in it.palaces)
        if (p.color == GiColor.pyeong) palaceById(p.palace)?.zoneLabel,
    ].whereType<String>().toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        _headerCard(theme, it),
        if (it.stage == ReadingStage.first) ...[
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: _openInnate,
            icon: const Icon(Icons.face_outlined),
            label: const Text('나의 관상 보기'),
          ),
        ],
        if (it.palaces.isNotEmpty) ...[
          _sectionTitle(theme, '부위별 기색'),
          for (final p in notable) _palaceTile(theme, p, t.palaceLines[p.palace]),
          if (calm.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '평소와 같은 곳: ${calm.join(', ')}',
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
        if (t.domains.isNotEmpty) ...[
          _sectionTitle(theme, '분야별 흐름'),
          for (final d in t.domains) _domainRow(theme, d),
        ],
        if (t.advice.isNotEmpty) ...[
          const SizedBox(height: 16),
          Card(
            color: theme.colorScheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('조언',
                      style: theme.textTheme.titleSmall?.copyWith(
                          color: theme.colorScheme.onSecondaryContainer)),
                  const SizedBox(height: 6),
                  Text(t.advice,
                      style: theme.textTheme.bodyLarge?.copyWith(
                          color: theme.colorScheme.onSecondaryContainer)),
                  if (t.luckyColor != null) ...[
                    const SizedBox(height: 8),
                    Text('오늘 가까이 두면 좋은 색: ${t.luckyColor}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSecondaryContainer)),
                  ],
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        for (final n in t.notes)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text('· $n', style: theme.textTheme.bodySmall),
          ),
        const SizedBox(height: 8),
        Text(kDisclaimer, style: theme.textTheme.bodySmall),
      ],
    );
  }

  double _weight(PalaceReading p) =>
      (_params.palaceWeights[p.palace] ?? 0) * p.score.abs();

  Widget _headerCard(ThemeData theme, Interpretation it) {
    final t = it.text;
    final flow = it.flowScore;
    final (IconData icon, Color color) = flow == null
        ? (Icons.remove, theme.colorScheme.outline)
        : flow > _params.noise
            ? (Icons.arrow_upward, Colors.green)
            : flow < -_params.noise
                ? (Icons.arrow_downward, Colors.deepOrange)
                : (Icons.remove, theme.colorScheme.outline);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${it.slot.label} · ${sijinLabel(widget.reading.takenAt)}',
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: 6),
            Text(t.headline, style: theme.textTheme.headlineSmall),
            if (it.index != null) ...[
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('기색 지수', style: theme.textTheme.bodyMedium),
                  const SizedBox(width: 8),
                  Text('${it.index}', style: theme.textTheme.displaySmall),
                  const SizedBox(width: 4),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Icon(icon, color: color, size: 22),
                  ),
                ],
              ),
            ],
            if (t.flow.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(t.flow, style: theme.textTheme.bodyMedium),
            ],
            if (t.outlook.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(t.outlook, style: theme.textTheme.bodyLarge),
            ],
            if (it.stage == ReadingStage.early) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: (it.baselineDays / _params.maturityDays).clamp(0.0, 1.0),
              ),
              const SizedBox(height: 4),
              Text(
                '기준선 ${it.baselineDays}/${_params.maturityDays}일',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(ThemeData theme, String title) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 4),
        child: Text(title, style: theme.textTheme.titleMedium),
      );

  Widget _palaceTile(ThemeData theme, PalaceReading p, String? line) {
    final def = palaceById(p.palace);
    if (def == null) return const SizedBox.shrink();
    final swatch = giColorSwatch(p.color);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: swatch,
                shape: BoxShape.circle,
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${def.zoneLabel} · ${def.name} · ${p.color.label}',
                  style: theme.textTheme.titleSmall,
                ),
                if (line != null) ...[
                  const SizedBox(height: 2),
                  Text(line, style: theme.textTheme.bodyMedium),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _domainRow(ThemeData theme, DomainLine d) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 44,
                  child: Text(d.domain.label, style: theme.textTheme.titleSmall),
                ),
                for (var i = 1; i <= 5; i++)
                  Icon(
                    i <= d.level ? Icons.star : Icons.star_border,
                    size: 18,
                    color: i <= d.level
                        ? const Color(0xFFF2B705)
                        : theme.colorScheme.outlineVariant,
                  ),
              ],
            ),
            const SizedBox(height: 2),
            Text(d.text, style: theme.textTheme.bodyMedium),
          ],
        ),
      );
}
