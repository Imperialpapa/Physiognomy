import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format.dart';
import '../../core/reading.dart';
import '../../core/reading_store.dart';
import '../analysis/exposure.dart';
import '../analysis/zones.dart';
import '../capture/capture_screen.dart';
import '../timeline/slot_clock.dart';
import 'zone_overlay.dart';

/// 측정 결과(수치 디버그) 화면.
class ResultScreen extends StatefulWidget {
  const ResultScreen({
    super.key,
    required this.store,
    required this.reading,
    required this.clock,
    this.fresh = false,
  });

  final ReadingStore store;
  final Reading reading;
  final SlotClock clock;

  /// 방금 촬영한 결과인지 (하단에 "한 번 더 측정" 버튼 표시).
  final bool fresh;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  Reading? _prev;

  /// 저장된 지표에 계산 지표(노출 보정한 얼굴 색)를 더한 값.
  late final Map<String, double> _values =
      withDerivedMetrics(widget.reading.metrics);
  Map<String, double> _prevValues = const {};
  bool _overlay = true;

  @override
  void initState() {
    super.initState();
    _loadPrevious();
  }

  /// 같은 엔진 버전의 직전 측정 (Δ 비교 대상).
  Future<void> _loadPrevious() async {
    final all = await widget.store.loadAll();
    Reading? prev;
    for (final r in all) {
      if (r.id != widget.reading.id &&
          r.engineVersion == widget.reading.engineVersion &&
          r.takenAt.isBefore(widget.reading.takenAt)) {
        prev = r;
      }
    }
    if (!mounted) return;
    setState(() {
      _prev = prev;
      _prevValues =
          prev == null ? const {} : withDerivedMetrics(prev.metrics);
    });
  }

  Future<void> _shareOverlay() async {
    final p = widget.reading.overlayPath;
    if (p == null) return;
    final f = widget.store.fileOf(p);
    if (!await f.exists()) return;
    await SharePlus.instance.share(ShareParams(
      files: [XFile(f.path, mimeType: 'image/jpeg')],
      text: '기색 측정 부위 확인 (${widget.reading.id})',
    ));
  }

  void _measureAgain() {
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
      builder: (_) => CaptureScreen(store: widget.store, clock: widget.clock),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.reading;
    final theme = Theme.of(context);
    final keys = _values.keys.toList()..sort(compareMetricKeys);
    List<String> group(String prefix) =>
        keys.where((k) => k.startsWith('$prefix.')).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.fresh ? '측정 완료' : '측정 상세'),
        actions: [
          IconButton(
            tooltip: '부위 이미지 공유',
            icon: const Icon(Icons.share_outlined),
            onPressed: _shareOverlay,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _summary(theme),
          const SizedBox(height: 12),
          if (r.cropPath != null) _cropView(widget.store.fileOf(r.cropPath!)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('부위 표시'),
            value: _overlay,
            onChanged: (v) => setState(() => _overlay = v),
          ),
          _section(theme, '얼굴 전체', group('face')),
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text('부위별 (좌·우는 본인 기준)',
                style: theme.textTheme.titleSmall),
          ),
          const Divider(),
          for (final z in zoneDefs) _zoneTile(theme, z),
          _section(theme, '형태 (단위: 두 눈 사이 거리)', group('shape')),
          _section(theme, '조명', group('light')),
          _section(theme, '자세 · 표정', [...group('pose'), ...group('prob')]),
          const SizedBox(height: 12),
          Text(
            '± 는 연속 3장 사이의 표준편차, Δ 는 직전 측정 대비 차이입니다. '
            'ΔL*·Δa*·Δb* 는 부위 값에서 얼굴 전체 값을 뺀 상대 지표입니다.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
      bottomNavigationBar: widget.fresh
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
                      child: FilledButton(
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

  Widget _summary(ThemeData theme) {
    final r = widget.reading;
    final prev = _prev;
    final tags = [
      if (r.flag('ringLight')) '링라이트',
      if (r.flag('glasses')) '안경',
      if (r.flag('makeup')) '화장',
      if (r.flag('bangs')) '앞머리',
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${r.slot.label} · ${sijinLabel(r.takenAt)}',
                style: theme.textTheme.titleMedium),
            const SizedBox(height: 2),
            Text('${formatDateTime(r.takenAt)} · 운세일 ${r.dayKey}'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _tag(theme, '품질 ${r.quality.toStringAsFixed(2)}'),
                _tag(theme, '프레임 ${r.frameQualities.length}장'),
                _tag(theme, '엔진 ${r.engineVersion}'),
                for (final t in tags) _tag(theme, t),
              ],
            ),
            if (prev != null) ...[
              const SizedBox(height: 8),
              Text(
                'Δ 비교 대상: ${formatDateTime(prev.takenAt)} (${prev.slot.label})',
                style: theme.textTheme.bodySmall,
              ),
            ],
            for (final w in r.warnings)
              Text('⚠ $w', style: TextStyle(color: theme.colorScheme.error)),
          ],
        ),
      ),
    );
  }

  Widget _tag(ThemeData theme, String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: theme.colorScheme.secondaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(text,
            style: TextStyle(
                fontSize: 12, color: theme.colorScheme.onSecondaryContainer)),
      );

  Widget _cropView(File crop) {
    return AspectRatio(
      aspectRatio: 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.file(
              crop,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const ColoredBox(
                color: Colors.black12,
                child: Center(child: Text('이미지 없음')),
              ),
            ),
            if (_overlay)
              CustomPaint(
                painter: ZoneOverlayPainter(
                  zones: widget.reading.zones,
                  counts: widget.reading.zoneCounts,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _section(ThemeData theme, String title, List<String> keys) {
    if (keys.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: theme.textTheme.titleSmall),
          const Divider(),
          for (final k in keys) _metricRow(theme, k),
        ],
      ),
    );
  }

  Widget _zoneTile(ThemeData theme, ZoneDef z) {
    final r = widget.reading;
    final n = r.zoneCounts[z.id] ?? 0;
    final has = r.metrics.containsKey('${z.id}.L');
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(left: 8, bottom: 8),
      leading: Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: has ? Color(0xFF000000 | z.color) : Colors.redAccent,
          shape: BoxShape.circle,
        ),
      ),
      title: Text('${z.label} · ${z.palace}'),
      subtitle: Text(
        has
            ? 'ΔL* ${formatDelta('${z.id}.dL', r.metrics['${z.id}.dL'])} · '
                'Δa* ${formatDelta('${z.id}.da', r.metrics['${z.id}.da'])} · '
                'Δb* ${formatDelta('${z.id}.db', r.metrics['${z.id}.db'])} · ${n}px'
            : '화소 부족 (${n}px): 가려졌거나 화면 밖이에요',
        style: theme.textTheme.bodySmall,
      ),
      children: [
        for (final s in zoneStatLabels.keys)
          if (r.metrics.containsKey('${z.id}.$s'))
            _metricRow(theme, '${z.id}.$s', label: zoneStatLabels[s]),
      ],
    );
  }

  Widget _metricRow(ThemeData theme, String key, {String? label}) {
    final r = widget.reading;
    final v = _values[key];
    final sd = r.spread[key];
    final pv = _prevValues[key];
    final delta = (v != null && pv != null) ? v - pv : null;
    const tabular = [FontFeature.tabularFigures()];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(flex: 5, child: Text(label ?? metricLabel(key))),
          Expanded(
            flex: 4,
            child: Text(
              '${formatMetric(key, v)}'
              '${sd != null && sd > 0 ? ' ±${formatMetric(key, sd)}' : ''}',
              textAlign: TextAlign.right,
              style: const TextStyle(fontFeatures: tabular),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              delta == null ? '' : 'Δ${formatDelta(key, delta)}',
              textAlign: TextAlign.right,
              style: theme.textTheme.bodySmall
                  ?.copyWith(fontFeatures: tabular),
            ),
          ),
        ],
      ),
    );
  }
}
