import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format.dart';
import '../../core/reading.dart';
import '../../core/reading_store.dart';
import '../analysis/engine.dart';
import '../analysis/exposure.dart';
import '../analysis/zones.dart';
import '../dialogue/answer.dart';
import '../learning/dataset.dart';
import '../reading/interpretation.dart';
import '../reading/reading_screen.dart';
import '../result/result_screen.dart';
import '../timeline/slot_clock.dart';
import 'csv_export.dart';
import 'repeatability.dart';

/// 기록 목록(세션별), 반복성 통계, 학습 데이터, CSV 내보내기.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.store, required this.clock});

  final ReadingStore store;
  final SlotClock clock;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<Reading> _all = const [];
  List<Interpretation> _interpretations = const [];
  List<Answer> _answers = const [];
  bool _loading = true;
  bool _keyOnly = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final all = await widget.store.loadAll();
    final interpretations = await widget.store.loadInterpretations();
    final answers = await widget.store.loadAnswers();
    if (!mounted) return;
    setState(() {
      _all = all;
      _interpretations = interpretations;
      _answers = answers;
      _loading = false;
    });
  }

  /// 반복성 통계는 현재 엔진 버전의 측정끼리만 비교한다.
  List<Reading> get _current =>
      _all.where((r) => r.engineVersion == kEngineVersion).toList();

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('기록 · 데이터'),
          actions: [
            IconButton(
              tooltip: 'CSV 내보내기',
              icon: const Icon(Icons.file_download_outlined),
              onPressed: _all.isEmpty ? null : _exportCsv,
            ),
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'deleteAll') _confirmDeleteAll();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'deleteAll', child: Text('전체 삭제')),
              ],
            ),
          ],
          bottom: const TabBar(tabs: [
            Tab(text: '기록'),
            Tab(text: '반복성'),
            Tab(text: '학습 데이터'),
          ]),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [_listTab(), _statsTab(), _learningTab()]),
      ),
    );
  }

  // ── 기록 탭 ────────────────────────────────────────────────────

  Widget _listTab() {
    if (_all.isEmpty) {
      return const Center(child: Text('아직 측정 기록이 없어요'));
    }
    final sessions = groupSessions(_all).reversed.toList();
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: sessions.length,
      itemBuilder: (context, i) {
        final s = sessions[i];
        final first = s.readings.first;
        return Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Text(
                  '세션 ${s.index} · ${formatMd(s.start)} ${formatHm(s.start)} · '
                  '${first.slot.label} · ${s.readings.length}회',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              for (final r in s.readings.reversed) _readingTile(r),
            ],
          ),
        );
      },
    );
  }

  Widget _readingTile(Reading r) {
    final crop = r.cropPath == null ? null : widget.store.fileOf(r.cropPath!);
    final old = r.engineVersion != kEngineVersion;
    return ListTile(
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 44,
          height: 44,
          child: crop == null
              ? const ColoredBox(color: Colors.black12)
              : Image.file(
                  crop,
                  fit: BoxFit.cover,
                  cacheWidth: 88,
                  errorBuilder: (_, _, _) =>
                      const ColoredBox(color: Colors.black12),
                ),
        ),
      ),
      title: Text('${formatHms(r.takenAt)} · 품질 ${r.quality.toStringAsFixed(2)}'),
      subtitle: Text(
        'L* ${formatMetric('face.L', r.metrics['face.L'])} · '
        'a* ${formatMetric('face.a', r.metrics['face.a'])} · '
        'b* ${formatMetric('face.b', r.metrics['face.b'])}'
        '${r.flag('ringLight') ? ' · 링라이트' : ''}'
        '${old ? ' · 엔진 ${r.engineVersion}' : ''}',
      ),
      trailing: _interpretationOf(r) == null
          ? null
          : const Tooltip(
              message: '풀이가 있는 측정',
              child: Icon(Icons.auto_awesome_outlined, size: 18),
            ),
      onTap: () => _open(r),
      onLongPress: () => _confirmDelete(r),
    );
  }

  /// 이 측정에 남겨 둔 풀이 (가장 나중 것).
  Interpretation? _interpretationOf(Reading r) {
    Interpretation? found;
    for (final i in _interpretations) {
      if (i.readingId == r.id) found = i;
    }
    return found;
  }

  /// 풀이가 있으면 풀이 화면을, 없으면 수치 화면을 연다.
  Future<void> _open(Reading r) async {
    final stored = _interpretationOf(r);
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => stored == null
          ? ResultScreen(store: widget.store, reading: r, clock: widget.clock)
          : ReadingScreen(
              store: widget.store,
              reading: r,
              clock: widget.clock,
              stored: stored,
            ),
    ));
  }

  // ── 반복성 탭 ──────────────────────────────────────────────────

  Widget _statsTab() {
    final theme = Theme.of(context);
    final report = computeRepeatability(_current);
    final rows = _keyOnly ? report.keyResults.toList() : report.metrics;
    final days = [
      for (final s in Slot.values) '${s.label} ${report.daysPerSlot[s] ?? 0}일',
    ].join(' · ');

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('반복성 검증 (엔진 $kEngineVersion)',
                    style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                Text('측정 ${report.readings}회 · 세션 ${report.sessions}개 '
                    '(연속 측정 세션 ${report.repeatSessions}개)'),
                Text('시간대별 측정일: $days'),
                const SizedBox(height: 14),
                _criterionSummary(
                  theme,
                  report.keyResultsFor(RepeatCriterion.ratio),
                  title: '기색(색) 지표',
                  rule: '측정 간 변동 ÷ 일간 변동 ≤ 1/3 (경계 ≤ 0.5)',
                  waiting: '한 자리에서 3회 이상 연속 측정한 세션과, '
                      '같은 시간대 측정일 3일 이상이 필요해요.',
                ),
                const SizedBox(height: 14),
                _criterionSummary(
                  theme,
                  report.keyResultsFor(RepeatCriterion.precision),
                  title: '형태 지표',
                  rule: '측정 간 변동계수 ≤ 2% (경계 ≤ 3%), 입꼬리 각도는 ≤ 1° (경계 ≤ 1.5°)',
                  waiting: '한 자리에서 3회 이상 연속 측정한 세션이 필요해요.',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        _exposureCard(theme),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: true, label: Text('주요 지표')),
            ButtonSegment(value: false, label: Text('전체 지표')),
          ],
          selected: {_keyOnly},
          onSelectionChanged: (s) => setState(() => _keyOnly = s.first),
        ),
        const SizedBox(height: 4),
        for (final m in rows) _repeatTile(m),
        const SizedBox(height: 12),
        Text(
          '측정 간: 같은 세션(15분 이내 연속 측정) 안의 표준편차\n'
          '일간: 같은 시간대에서 날짜별 대푯값(중앙값)의 표준편차\n'
          '프레임: 측정 1회를 이루는 연속 3장 사이의 표준편차(중앙값)\n'
          '형태 지표는 날마다 거의 변하지 않아야 정상이라, 일간 비율 대신 '
          '측정 간 변동계수(측정 간 ÷ 평균)로 판정해요. '
          '조명·자세·표정 값은 측정 조건이라 참고로만 보여 줘요.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _criterionSummary(
    ThemeData theme,
    List<MetricRepeatability> results, {
    required String title,
    required String rule,
    required String waiting,
  }) {
    final judged =
        results.where((m) => m.verdict != RepeatVerdict.insufficient).length;
    final pass = results.where((m) => m.verdict == RepeatVerdict.pass).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          judged == 0 ? '$title · 판정 대기' : '$title · $judged개 중 $pass개 통과',
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 6),
        if (judged == 0)
          Text(waiting, style: theme.textTheme.bodyMedium)
        else
          LinearProgressIndicator(value: pass / judged),
        const SizedBox(height: 4),
        Text('기준: $rule', style: theme.textTheme.bodySmall),
      ],
    );
  }

  static (Color, String) _verdictStyle(RepeatVerdict v) => switch (v) {
        RepeatVerdict.pass => (Colors.green, '통과'),
        RepeatVerdict.borderline => (Colors.orange, '경계'),
        RepeatVerdict.fail => (Colors.red, '미달'),
        RepeatVerdict.insufficient => (Colors.grey, '부족'),
        RepeatVerdict.info => (Colors.blueGrey, '참고'),
      };

  /// 얼굴 전체 색의 노출 보정 전후 비교. 보정값이 있는 측정끼리만 견준다.
  Widget _exposureCard(ThemeData theme) {
    const rows = [
      ('face.L', kFaceLn, '밝기 L*'),
      ('face.a', kFaceAn, '붉은기 a*'),
      ('face.b', kFaceBn, '노란기 b*'),
    ];
    final usable = [
      for (final r in _current)
        if (normalizedFace(r.metrics).isNotEmpty) r,
    ];
    final report = computeRepeatability(usable, metrics: [
      for (final (raw, norm, _) in rows) ...[raw, norm],
    ]);
    MetricRepeatability of(String key) =>
        report.metrics.firstWhere((m) => m.metric == key);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('얼굴 전체 색 · 노출 보정', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            if (usable.isEmpty)
              const Text('이 버전으로 측정한 기록부터 보정값이 생겨요. '
                  '얼굴 양옆으로 벽이 보이게 찍어 주세요.')
            else ...[
              Text('보정값이 있는 측정 ${usable.length}회'),
              const SizedBox(height: 8),
              for (final (raw, norm, label) in rows)
                () {
                  final before = of(raw);
                  final after = of(norm);
                  final (color, word) = _verdictStyle(after.verdict);
                  final ratio = after.ratio;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(label, style: theme.textTheme.titleSmall),
                              Text(
                                '측정 간 ${formatMetric(raw, before.withinSd)}'
                                ' → ${formatMetric(norm, after.withinSd)}'
                                ' · 일간 ${formatMetric(norm, after.dayToDaySd)}',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          ratio.isFinite
                              ? '${ratio.toStringAsFixed(2)} $word'
                              : word,
                          style: TextStyle(
                              color: color, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  );
                }(),
            ],
            const SizedBox(height: 4),
            Text(
              '카메라가 켤 때마다 다르게 잡는 노출을 얼굴 양옆 배경의 밝기에 견줘 지운 값이에요. '
              '"측정 간 a → b"는 보정 전과 후의 측정 잡음이고, 오른쪽은 보정 후의 '
              '측정 간 ÷ 일간이에요. 지금은 기록만 하고 풀이에는 쓰지 않아요. '
              '이 값이 1/3 아래로 내려오면 얼굴 전체의 변화를 풀이에 넣을 수 있어요.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _repeatTile(MetricRepeatability m) {
    final (Color color, String label) = _verdictStyle(m.verdict);
    final score = m.score;
    final scoreText = !score.isFinite
        ? null
        : switch (m.criterion) {
            RepeatCriterion.precision => m.isAbsolutePrecision
                ? '${score.toStringAsFixed(1)}°'
                : '${(score * 100).toStringAsFixed(1)}%',
            RepeatCriterion.ratio ||
            RepeatCriterion.condition =>
              score.toStringAsFixed(2),
          };
    final k = m.metric;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      title: Text(metricLabel(k)),
      subtitle: Text(
        '측정 간 ${formatMetric(k, m.withinSd)} · 일간 ${formatMetric(k, m.dayToDaySd)} · '
        '프레임 ${formatMetric(k, m.burstSd)} · n=${m.n}',
      ),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          scoreText == null ? label : '$scoreText $label',
          style: TextStyle(color: color, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  // ── 학습 데이터 탭 ───────────────────────────────────────────────

  Widget _learningTab() {
    final theme = Theme.of(context);
    final dataset =
        buildDataset(interpretations: _interpretations, answers: _answers);
    final stats = learningStats(dataset);
    final answered = _answers.where((a) => !a.skipped).length;
    final rho = stats.indexVsRating;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('쌓인 데이터', style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                Text('풀이 ${_interpretations.length}건 · '
                    '답변 $answered건 (건너뜀 ${_answers.length - answered}건)'),
                Text('하루 평가가 붙은 날 ${stats.labeledDays}일 · '
                    '그중 기색 지수와 짝지어진 날 ${stats.pairedDays}일'),
                const SizedBox(height: 14),
                Text('기색 지수와 하루 평가의 상관', style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                if (rho.isFinite)
                  Text(
                    'ρ = ${rho.toStringAsFixed(2)} (${stats.pairedDays}일)',
                    style: theme.textTheme.headlineSmall,
                  )
                else
                  const Text('짝지어진 날이 $kMinDaysForCorrelation일 이상이면 보여 드려요.'),
                const SizedBox(height: 4),
                Text(
                  '$kDaysForMeaningfulCorrelation일이 되기 전에는 우연히 크게 나올 수 있어요. '
                  '풀이가 맞는지 따져 보는 내부 지표이고, 지금의 풀이에는 쓰지 않아요.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  onPressed:
                      dataset.isEmpty ? null : () => _exportDataset(dataset),
                  icon: const Icon(Icons.file_download_outlined),
                  label: const Text('학습 데이터 CSV 내보내기'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '한 행이 하루예요. 그날 가장 이른 시간대의 풀이(판정에 쓴 수치와 규칙 버전)에 '
          '다음 측정 때 받은 하루 평가와 분야별 일을 이어 붙여요.\n'
          '질문은 풀이를 보여 주기 전에 하고, 판정에는 얼굴 측정값만 써요. '
          '답변은 문장을 다듬는 데만 쓰여요.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  Future<void> _exportDataset(List<LabeledDay> dataset) async {
    try {
      final dir = await getTemporaryDirectory();
      final file = File(
          '${dir.path}/gisaek_dataset_${ReadingStore.idFor(DateTime.now())}.csv');
      await file.writeAsString(buildDatasetCsv(dataset), flush: true);
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path, mimeType: 'text/csv')],
        subject: '기색 학습 데이터',
        text: '기색 학습 데이터 ${dataset.length}일',
      ));
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('내보내지 못했어요: $e')));
    }
  }

  // ── 내보내기 · 삭제 ─────────────────────────────────────────────

  Future<void> _exportCsv() async {
    try {
      final sessionOf = {
        for (final s in groupSessions(_all))
          for (final r in s.readings) r.id: s.index,
      };
      final csv = buildReadingsCsv(_all, sessionOf: sessionOf);
      final dir = await getTemporaryDirectory();
      final file = File(
          '${dir.path}/gisaek_readings_${ReadingStore.idFor(DateTime.now())}.csv');
      await file.writeAsString(csv, flush: true);
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path, mimeType: 'text/csv')],
        subject: '기색 측정 데이터',
        text: '기색 Phase 0 측정 데이터 ${_all.length}회',
      ));
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('내보내지 못했어요: $e')));
    }
  }

  Future<void> _confirmDelete(Reading r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('이 측정을 지울까요?'),
        content: Text(
            '${formatMd(r.takenAt)} ${formatHms(r.takenAt)} 측정과 사진이 삭제됩니다.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('취소')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('삭제')),
        ],
      ),
    );
    if (ok != true) return;
    await widget.store.delete({r.id});
    await _load();
  }

  Future<void> _confirmDeleteAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('모든 기록을 지울까요?'),
        content: Text(
            '측정 ${_all.length}회와 사진, 풀이, 답변이 모두 삭제되고 되돌릴 수 없어요.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('취소')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('전체 삭제')),
        ],
      ),
    );
    if (ok != true) return;
    await widget.store.deleteAll();
    await _load();
  }
}
