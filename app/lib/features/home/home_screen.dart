import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../core/reading.dart';
import '../../core/reading_store.dart';
import '../capture/capture_screen.dart';
import '../history/history_screen.dart';
import '../physiognomy/innate.dart';
import '../physiognomy/innate_screen.dart';
import '../reading/interpretation.dart';
import '../reading/reading_screen.dart';
import '../reading/rules.dart';
import '../saju/profile_store.dart';
import '../saju/profile_store_settings.dart';
import '../saju/saju.dart';
import '../saju/ui/saju_home_card.dart';
import '../saju/ui/saju_screen.dart';
import '../timeline/slot_clock.dart';
import 'home_shortcut.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.store,
    this.sajuStore,
    this.measurement,
    this.shortcut,
  });

  /// 이미 열어 둔 저장소 (테스트용). 없으면 앱 문서 폴더의 저장소를 연다.
  final ReadingStore? store;

  /// 생년월일을 두는 곳 (테스트용). 없으면 폰은 설정 파일, 웹은 브라우저 저장소.
  final SajuProfileStore? sajuStore;

  /// 얼굴 측정을 쓸 수 있는 곳인지. 없으면 웹이 아닐 때 쓸 수 있다고 본다.
  /// 웹에서는 사주만 열고, 관상·기색은 준비 중이라고 알린다.
  final bool? measurement;

  /// 홈 화면 바로가기를 만드는 길 (테스트용). 없으면 지금 도는 곳에 맞춘다.
  final HomeShortcut? shortcut;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late ReadingStore? _store = widget.store;
  late final bool _measurement = widget.measurement ?? !kIsWeb;
  late SajuProfileStore? _sajuStore =
      widget.sajuStore ?? (_measurement ? null : browserSajuProfileStore());
  late final HomeShortcut _shortcut = widget.shortcut ?? createHomeShortcut();

  /// 이번에 바로가기를 만들었는지. 만든 뒤에는 다시 권하지 않는다.
  bool _shortcutMade = false;
  SajuProfile? _saju;
  StreamSubscription<void>? _storeChanges;
  late final AppLifecycleListener _lifecycle;
  Object? _error;
  List<Reading> _readings = const [];
  List<Interpretation> _interpretations = const [];
  int _wakeMinutes = 7 * 60;

  SlotClock get _clock => SlotClock(wakeMinutes: _wakeMinutes);

  @override
  void initState() {
    super.initState();
    // 앱을 켜 둔 채 시간이 지나면 시간대·운세일 표시를 다시 계산한다.
    _lifecycle = AppLifecycleListener(onResume: () {
      if (mounted) setState(() {});
    });
    _load();
  }

  @override
  void dispose() {
    _storeChanges?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!_measurement) {
      await _loadSaju();
      return;
    }
    try {
      final store = _store ?? await ReadingStore.open();
      if (!mounted) return;
      _storeChanges ??= store.changes.listen((_) => _load());
      final readings = await store.loadAll();
      final interpretations = await store.loadInterpretations();
      final wake = await store.loadWakeMinutes();
      if (!mounted) return;
      setState(() {
        _store = store;
        _sajuStore ??= SettingsSajuProfileStore(store);
        _readings = readings;
        _interpretations = interpretations;
        _wakeMinutes = wake;
        _error = null;
      });
      await _loadSaju();
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  Future<void> _loadSaju() async {
    final saju = await _sajuStore?.load();
    if (!mounted) return;
    setState(() => _saju = saju);
  }

  Future<void> _openSaju() async {
    final profiles = _sajuStore;
    if (profiles == null) return;
    final store = _store;
    await openSaju(
      context,
      profiles: profiles,
      faceComingSoon: !_measurement,
      loadFaceType: store == null
          ? null
          : () async => computeInnate(await store.loadAll(),
                  params: await store.loadRuleParams())
              .faceType,
    );
    await _loadSaju();
  }

  Future<void> _push(Widget Function(ReadingStore store) builder) async {
    final store = _store;
    if (store == null) return;
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => builder(store)));
    await _load();
  }

  Future<void> _openCapture() =>
      _push((store) => CaptureScreen(store: store, clock: _clock));

  Future<void> _openHistory() =>
      _push((store) => HistoryScreen(store: store, clock: _clock));

  Future<void> _openInnate() => _push((store) => InnateScreen(store: store));

  /// 오늘의 가장 최근 풀이와 그 측정.
  (Interpretation, Reading)? _todayReading(String todayKey) {
    for (final i in _interpretations.reversed) {
      if (i.dayKey != todayKey) continue;
      for (final r in _readings) {
        if (r.id == i.readingId) return (i, r);
      }
    }
    return null;
  }

  Future<void> _pickWakeTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _wakeMinutes ~/ 60, minute: _wakeMinutes % 60),
      helpText: '평소 기상 시각',
    );
    if (picked == null) return;
    final minutes = picked.hour * 60 + picked.minute;
    await _store?.saveWakeMinutes(minutes);
    if (!mounted) return;
    setState(() => _wakeMinutes = minutes);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!_measurement) return _sajuOnlyHome(theme);
    final now = DateTime.now();
    final clock = _clock;
    final todayKey = clock.dayKeyOf(now);
    final today = _readings.where((r) => r.dayKey == todayKey).length;
    final ready = _store != null;
    final latest = _todayReading(todayKey);
    final days = {for (final r in _readings) r.dayKey}.length;
    const params = RuleParams.defaults;

    return Scaffold(
      appBar: AppBar(title: const Text('기색')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('지금은 ${clock.slotOf(now).label} 시간대',
                      style: theme.textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text('${sijinLabel(now)} · 운세일 $todayKey'),
                  const SizedBox(height: 4),
                  Text('오늘 측정 $today회 · 전체 ${_readings.length}회'),
                  if (ready && days < params.maturityDays) ...[
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                        value: days / params.maturityDays),
                    const SizedBox(height: 4),
                    Text(
                      '기준선 완성까지 ${params.maturityDays - days}일 남았어요 '
                      '($days/${params.maturityDays}일)',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (latest != null) ...[
            const SizedBox(height: 8),
            _todayCard(theme, latest.$1, latest.$2),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: ready ? _openCapture : null,
            icon: const Icon(Icons.camera_front_outlined),
            label: const Text('측정 시작'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: ready ? _openInnate : null,
            icon: const Icon(Icons.face_outlined),
            label: const Text('나의 관상'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          ),
          const SizedBox(height: 8),
          SajuHomeCard(
            profile: _saju,
            onTap: _sajuStore == null ? null : _openSaju,
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: ready ? _openHistory : null,
            icon: const Icon(Icons.query_stats),
            label: Text('기록 · 데이터 (${_readings.length})'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text('저장소를 열지 못했어요: $_error',
                style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 16),
          const _GuideCard(),
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(Icons.alarm),
            title: const Text('기상 시각'),
            subtitle: const Text('아침·점심·저녁 시간대를 나누는 기준이에요'),
            trailing: Text(SlotClock.formatHm(_wakeMinutes),
                style: theme.textTheme.titleMedium),
            onTap: ready ? _pickWakeTime : null,
          ),
          const SizedBox(height: 8),
          Text(
            '전통 관상과 명리 해석에 따른 오락용 풀이입니다. '
            '사진과 수치, 풀이, 답변, 생년월일은 모두 이 기기에만 저장됩니다.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  /// 얼굴 측정이 없는 곳(웹)의 홈: 사주만 열고, 관상은 준비 중이라고 알린다.
  /// 브라우저가 설치 창을 내주면 그 창을, 아니면 직접 만드는 순서를 보여 준다.
  Future<void> _makeShortcut() async {
    if (_shortcut.canPrompt) {
      final added = await _shortcut.prompt();
      if (!mounted) return;
      if (added) {
        setState(() => _shortcutMade = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('홈 화면에 바로가기를 만들었어요.')),
        );
      }
      return;
    }
    final steps = shortcutSteps(_shortcut.browser);
    final note = shortcutNote(_shortcut.browser);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) {
        final theme = Theme.of(context);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('홈 화면에 바로가기 만들기', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  '이 브라우저에서는 아래 순서로 직접 만들어요.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                for (final (i, step) in steps.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 28,
                          child: Text(
                            '${i + 1}',
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(step, style: theme.textTheme.bodyLarge),
                        ),
                      ],
                    ),
                  ),
                if (note != null) ...[
                  const SizedBox(height: 8),
                  Text(note, style: theme.textTheme.bodySmall),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _sajuOnlyHome(ThemeData theme) => Scaffold(
        appBar: AppBar(title: const Text('기색')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SajuHomeCard(profile: _saju, onTap: _openSaju),
                const SizedBox(height: 8),
                Card(
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: const ListTile(
                    leading: Icon(Icons.face_outlined),
                    title: Text('관상 · 기색'),
                    subtitle: Text('휴대폰 앱으로 준비 중…'),
                  ),
                ),
                // 바로가기로 연 화면에서는 다시 권하지 않는다
                if (_shortcut.supported &&
                    !_shortcut.standalone &&
                    !_shortcutMade) ...[
                  const SizedBox(height: 8),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.add_to_home_screen),
                      title: const Text('홈 화면에 바로가기 만들기'),
                      subtitle: const Text('매일 아이콘 한 번으로 오늘의 운세를 열어요'),
                      onTap: _makeShortcut,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  '전통 명리 해석에 따른 오락용 풀이입니다. '
                  '생년월일은 이 브라우저에만 저장됩니다.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      );

  Widget _todayCard(ThemeData theme, Interpretation it, Reading reading) {
    final store = _store;
    return Card(
      color: theme.colorScheme.secondaryContainer,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: store == null
            ? null
            : () => _push((store) => ReadingScreen(
                  store: store,
                  reading: reading,
                  clock: _clock,
                  stored: it,
                )),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('오늘 ${it.slot.label} 기색',
                        style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.onSecondaryContainer)),
                    const SizedBox(height: 4),
                    Text(it.text.headline,
                        style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.onSecondaryContainer)),
                  ],
                ),
              ),
              if (it.index != null)
                Text('${it.index}',
                    style: theme.textTheme.headlineMedium?.copyWith(
                        color: theme.colorScheme.onSecondaryContainer)),
              Icon(Icons.chevron_right,
                  color: theme.colorScheme.onSecondaryContainer),
            ],
          ),
        ),
      ),
    );
  }
}

class _GuideCard extends StatelessWidget {
  const _GuideCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const steps = [
      '세안 후 화장하지 않은 상태로, 늘 같은 자리·같은 조명에서 찍어요.',
      '얼굴 양옆으로 밝은 벽이 보이게 찍어요. 벽 밝기에 견줘 카메라 노출 차이를 지워요.',
      '아침에 찍는 것이 가장 좋아요. 같은 시간대 기록이 쌓여야 기준선이 정확해져요.',
      '측정 직후 지난 하루를 묻는 질문이 나와요. 답이 쌓여야 풀이를 다듬을 수 있어요.',
      '한 자리에서 여러 번 재면 그 측정들의 중앙값으로 풀이해요.',
    ];
    return Card(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('잘 찍는 방법', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            for (var i = 0; i < steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('${i + 1}. ${steps[i]}'),
              ),
          ],
        ),
      ),
    );
  }
}
