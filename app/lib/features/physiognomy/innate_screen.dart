import 'package:flutter/material.dart';

import '../../core/reading_store.dart';
import '../reading/rules.dart';
import '../reading/templates.dart' show kDisclaimer;
import '../saju/profile_store.dart';
import '../saju/profile_store_settings.dart';
import '../saju/saju.dart';
import '../saju/saju_text.dart';
import '../saju/ui/saju_screen.dart';
import 'innate.dart';

/// 나의 관상: 타고난 관상 풀이 (설계서 7.1절).
class InnateScreen extends StatefulWidget {
  const InnateScreen({super.key, required this.store, this.sajuStore});

  final ReadingStore store;

  /// 생년월일을 두는 곳 (테스트용). 없으면 측정 기록과 같은 설정 파일.
  final SajuProfileStore? sajuStore;

  @override
  State<InnateScreen> createState() => _InnateScreenState();
}

class _InnateScreenState extends State<InnateScreen> {
  InnateReading? _reading;
  RuleParams _params = RuleParams.defaults;
  Object? _error;
  late final SajuProfileStore _sajuStore =
      widget.sajuStore ?? SettingsSajuProfileStore(widget.store);
  SajuProfile? _saju;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final readings = await widget.store.loadAll();
      final params = await widget.store.loadRuleParams();
      final saju = await _sajuStore.load();
      if (!mounted) return;
      setState(() {
        _params = params;
        _reading = computeInnate(readings, params: params);
        _saju = saju;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  Future<void> _openSaju() async {
    await openSaju(
      context,
      profiles: _sajuStore,
      loadFaceType: () async => _reading?.faceType,
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = _reading;
    return Scaffold(
      appBar: AppBar(title: const Text('나의 관상')),
      body: _error != null
          ? Center(child: Text('불러오지 못했어요: $_error'))
          : r == null
              ? const Center(child: CircularProgressIndicator())
              : r.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          '아직 풀이할 측정이 없어요.\n먼저 한 번 측정해 주세요.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : _body(theme, r),
    );
  }

  Widget _body(ThemeData theme, InnateReading r) {
    final type = r.faceType;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (type != null) _faceCard(theme, r, type),
        const SizedBox(height: 8),
        for (final t in r.traits) _traitCard(theme, t),
        _sajuCard(theme, r),
        const SizedBox(height: 12),
        Text(
          '측정 ${r.readings}회(${r.days}일)의 중앙값으로 풀었어요. '
          '측정이 쌓일수록 풀이가 안정돼요. "참고"로 표시한 항목은 자세와 표정에 따라 '
          '달라질 수 있어요.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 4),
        Text(
          '이마 높이(상정)와 화형(火形)은 아직 재지 못해 풀이에서 뺐어요.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 4),
        Text(kDisclaimer, style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        _numbers(theme, r),
      ],
    );
  }

  Widget _faceCard(ThemeData theme, InnateReading r, FaceType type) {
    final second = r.secondary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('얼굴형 · 오행', style: theme.textTheme.labelLarge),
            const SizedBox(height: 6),
            Text('${type.label}(${type.hanja})',
                style: theme.textTheme.headlineSmall),
            const SizedBox(height: 2),
            Text(type.shape, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 8),
            Text(type.text, style: theme.textTheme.bodyLarge),
            if (r.balanced) ...[
              const SizedBox(height: 8),
              Text(
                '어느 한쪽으로 뚜렷이 치우치지 않은 고른 얼굴형이에요. 가장 가까운 쪽을 보여 드렸어요.',
                style: theme.textTheme.bodyMedium,
              ),
            ],
            if (second != null) ...[
              const SizedBox(height: 8),
              Text(
                '${second.label}(${second.hanja})의 기운도 함께 있어요. ${second.text}',
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 얼굴형의 오행과 사주의 어울림. 생년월일을 넣기 전에는 넣는 길을 보여 준다.
  Widget _sajuCard(ThemeData theme, InnateReading r) {
    final type = r.faceType;
    final profile = _saju;
    final chart = profile == null ? null : computeSaju(profile);
    final combo =
        type != null && chart != null ? faceCombo(type, chart) : null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('관상과 사주', style: theme.textTheme.labelLarge),
            const SizedBox(height: 6),
            if (combo != null) ...[
              Text(combo.title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(combo.text, style: theme.textTheme.bodyLarge),
            ] else
              Text(
                chart == null
                    ? '생년월일을 넣으면 얼굴형의 오행과 사주를 함께 풀어 드려요.'
                    : '얼굴형이 정해지면 사주와 함께 풀어 드려요.',
                style: theme.textTheme.bodyLarge,
              ),
            const SizedBox(height: 8),
            FilledButton.tonal(
              onPressed: _openSaju,
              child: Text(chart == null ? '생년월일 넣기' : '사주 보기'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _traitCard(ThemeData theme, TraitResult t) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child:
                        Text(t.def.title, style: theme.textTheme.titleSmall),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      t.label,
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(t.text, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 8),
              Text(
                '${t.def.source} · 측정 ${t.def.stability.label}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );

  /// 기준값 보정용: 측정값과 기준값을 그대로 보여 준다.
  Widget _numbers(ThemeData theme, InnateReading r) {
    const tabular = [FontFeature.tabularFigures()];
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text('측정값 보기', style: theme.textTheme.titleSmall),
      subtitle: Text(
        '규칙 ${r.ruleVersion} · 숫자 ${r.paramsVersion}',
        style: theme.textTheme.bodySmall,
      ),
      children: [
        for (final e in r.values.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(flex: 3, child: Text(_valueLabels[e.key] ?? e.key)),
                Expanded(
                  flex: 2,
                  child: Text(
                    e.value.toStringAsFixed(3),
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontFeatures: tabular),
                  ),
                ),
                Expanded(
                  flex: 4,
                  child: Text(
                    _priorText(e.key, e.value),
                    textAlign: TextAlign.right,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(fontFeatures: tabular),
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 8),
          child: Text(
            '기준값은 초기 추정이에요. 여러 사람의 측정이 모이면 그 분포로 바꿉니다.',
            style: theme.textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  String _priorText(String id, double value) {
    final prior = _params.traitPriors[id];
    if (prior == null || prior.length != 2 || prior[1] <= 0) return '';
    final z = (value - prior[0]) / prior[1];
    final sign = z >= 0 ? '+' : '−';
    return '기준 ${prior[0].toStringAsFixed(2)}±${prior[1].toStringAsFixed(2)} · '
        'z $sign${z.abs().toStringAsFixed(1)}';
  }
}

const _valueLabels = <String, String>{
  'wl': '얼굴 폭 ÷ 길이',
  'jaw': '턱 폭 ÷ 광대 폭',
  'samjeong': '중정 ÷ 하정',
  'browGap': '미간 폭',
  'browH': '눈썹 높이',
  'eye': '눈 뜬 정도',
  'noseW': '코 폭',
  'mouthW': '입 폭',
};
