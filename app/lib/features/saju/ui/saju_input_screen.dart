import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../lunar_calendar.dart';
import '../profile_store.dart';
import '../saju.dart';
import 'saju_style.dart';
import 'saju_widgets.dart';

/// 생년월일시를 넣는 화면. 저장하면 넣은 값을 돌려주며 닫힌다.
class SajuInputScreen extends StatefulWidget {
  const SajuInputScreen({
    super.key,
    required this.profiles,
    this.initial,
    this.now,
  });

  final SajuProfileStore profiles;

  /// 고칠 때: 넣어 둔 값.
  final SajuProfile? initial;

  /// 오늘 (테스트용). 앞날의 생일을 막는 데 쓴다.
  final DateTime? now;

  @override
  State<SajuInputScreen> createState() => _SajuInputScreenState();
}

class _SajuInputScreenState extends State<SajuInputScreen> {
  final _date = TextEditingController();
  final _time = TextEditingController();
  bool _lunar = false;
  bool _leap = false;
  bool _timeUnknown = false;
  Gender? _gender;
  bool _localMeanTime = true;
  bool _lateZiSameDay = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.initial;
    if (p != null) {
      _date.text =
          '${p.year.toString().padLeft(4, '0')}${_two(p.month)}${_two(p.day)}';
      final m = p.minuteOfDay;
      if (m == null) {
        _timeUnknown = true;
      } else {
        _time.text = '${_two(m ~/ 60)}${_two(m % 60)}';
      }
      _lunar = p.lunar;
      _leap = p.leapMonth;
      _gender = p.gender;
      _localMeanTime = p.localMeanTime;
      _lateZiSameDay = p.lateZiSameDay;
    }
  }

  @override
  void dispose() {
    _date.dispose();
    _time.dispose();
    super.dispose();
  }

  /// 넣은 날짜의 해와 달 (여덟 자리를 다 넣었을 때).
  (int, int, int)? get _ymd {
    final t = _date.text;
    if (t.length != 8) return null;
    return (
      int.parse(t.substring(0, 4)),
      int.parse(t.substring(4, 6)),
      int.parse(t.substring(6, 8)),
    );
  }

  /// 넣은 달이 그 해의 윤달이 될 수 있는지.
  bool get _leapPossible {
    final d = _ymd;
    return _lunar && d != null && lunarLeapMonth(d.$1) == d.$2;
  }

  /// 지금까지 넣은 값으로 만든 입력. 덜 넣었거나 틀리면 null 과 까닭.
  (SajuProfile?, String?) _draft() {
    final d = _ymd;
    if (d == null) return (null, null);
    final (y, m, day) = d;
    if (y < 1900) return (null, '1900년부터 넣을 수 있어요.');

    int? minute;
    if (!_timeUnknown) {
      final t = _time.text;
      if (t.length != 4) return (null, null);
      final h = int.parse(t.substring(0, 2)), mi = int.parse(t.substring(2));
      if (h > 23 || mi > 59) return (null, '시각은 00:00부터 23:59까지예요.');
      minute = h * 60 + mi;
    }

    final profile = SajuProfile(
      year: y,
      month: m,
      day: day,
      lunar: _lunar,
      leapMonth: _lunar && _leap && _leapPossible,
      minuteOfDay: minute,
      gender: _gender,
      localMeanTime: _localMeanTime,
      lateZiSameDay: _lateZiSameDay,
      createdAt: widget.initial?.createdAt,
    );
    final solar = profile.solarDate;
    if (solar == null) {
      if (_lunar && y > 2049) return (null, '음력은 2049년까지 넣을 수 있어요.');
      return (null, _lunar ? '음력에 없는 날짜예요.' : '달력에 없는 날짜예요.');
    }
    final now = widget.now ?? DateTime.now();
    if (solar.isAfter(DateTime.utc(now.year, now.month, now.day))) {
      return (null, '아직 오지 않은 날이에요.');
    }
    return (profile, null);
  }

  Future<void> _save(SajuProfile draft) async {
    if (_saving) return;
    setState(() => _saving = true);
    final profile = draft.copyWith(
      createdAt: draft.createdAt ?? (widget.now ?? DateTime.now()),
    );
    try {
      await widget.profiles.save(profile);
    } on Object {
      // 저장하지 못해도 이번에는 풀이를 보여 준다
    }
    if (mounted) Navigator.of(context).pop(profile);
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: sajuTheme(),
    child: Builder(builder: _scaffold),
  );

  Widget _scaffold(BuildContext context) {
    final theme = Theme.of(context);
    final (draft, error) = _draft();
    final chart = draft == null ? null : computeSaju(draft);

    return Scaffold(
      appBar: AppBar(title: Text(widget.initial == null ? '사주' : '생년월일 고치기')),
      body: LayoutBuilder(
        builder: (context, box) {
          final side = math.max(20.0, (box.maxWidth - 560) / 2);
          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(side, 8, side, 24),
                  children: _fields(theme, chart),
                ),
              ),
              // 풀기 버튼은 늘 보이게 아래에 붙여 둔다 (자판이 올라오면 그 위로 온다)
              SafeArea(
                top: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(side, 8, side, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            error,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.error,
                            ),
                          ),
                        ),
                      FilledButton(
                        onPressed: draft == null || chart == null
                            ? null
                            : () => _save(draft),
                        child: Text(
                          widget.initial == null ? '사주 풀기' : '고친 값으로 풀기',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _fields(ThemeData theme, SajuChart? chart) {
    final digits = [FilteringTextInputFormatter.digitsOnly];
    return [
      Text(
        '태어난 날과 시각을 알려 주세요',
        style: theme.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 6),
      Text(
        '넣은 값은 이 기기에만 저장되고 밖으로 나가지 않아요.',
        style: theme.textTheme.bodyMedium?.copyWith(color: SajuColors.inkSoft),
      ),
      const SizedBox(height: 24),

      // 달력
      Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ChoiceChip(
            label: const Text('양력'),
            selected: !_lunar,
            onSelected: (_) => setState(() => _lunar = false),
          ),
          ChoiceChip(
            label: const Text('음력'),
            selected: _lunar,
            onSelected: (_) => setState(() => _lunar = true),
          ),
          if (_leapPossible)
            FilterChip(
              label: const Text('윤달'),
              selected: _leap,
              onSelected: (v) => setState(() => _leap = v),
            ),
        ],
      ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('saju-date'),
        controller: _date,
        keyboardType: TextInputType.number,
        inputFormatters: [...digits, LengthLimitingTextInputFormatter(8)],
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(
          labelText: '생년월일 여덟 자리',
          hintText: '19900515',
        ),
      ),
      const SizedBox(height: 16),
      TextField(
        key: const Key('saju-time'),
        controller: _time,
        enabled: !_timeUnknown,
        keyboardType: TextInputType.number,
        inputFormatters: [...digits, LengthLimitingTextInputFormatter(4)],
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(
          labelText: '태어난 시각 네 자리 (24시간)',
          hintText: '0720',
        ),
      ),
      CheckboxListTile(
        value: _timeUnknown,
        onChanged: (v) => setState(() => _timeUnknown = v ?? false),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: const Text('태어난 시각을 몰라요'),
        subtitle: const Text('시주를 빼고 세 기둥으로 풀어요'),
      ),
      if (chart != null) ...[const SizedBox(height: 4), _preview(theme, chart)],
      const SizedBox(height: 16),

      // 성별
      Text('성별', style: theme.textTheme.titleSmall),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        children: [
          for (final g in Gender.values)
            ChoiceChip(
              label: Text(g.label),
              selected: _gender == g,
              onSelected: (v) => setState(() => _gender = v ? g : null),
            ),
        ],
      ),
      const SizedBox(height: 6),
      Text(
        '대운(10년 단위의 흐름)이 흐르는 방향을 정하는 데만 써요. 넣지 않으면 대운 없이 풀어요.',
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 8),

      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text('계산 방식', style: theme.textTheme.titleSmall),
        subtitle: Text('잘 모르면 그대로 두세요', style: theme.textTheme.bodySmall),
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _localMeanTime,
            onChanged: (v) => setState(() => _localMeanTime = v),
            title: const Text('지역시로 고쳐 보기'),
            subtitle: const Text(
              '한국의 시계는 해의 위치보다 30분쯤 빨라요. 켜면 동경 127.5도 기준으로 고쳐서 시주를 세워요.',
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _lateZiSameDay,
            onChanged: (v) => setState(() => _lateZiSameDay = v),
            title: const Text('야자시를 따로 보기'),
            subtitle: const Text(
              '밤 11시부터 자정 사이에 태어났을 때, 일주를 다음 날이 아니라 그날 것으로 봐요.',
            ),
          ),
        ],
      ),
    ];
  }

  /// 넣는 대로 네 기둥을 미리 보여 준다.
  Widget _preview(ThemeData theme, SajuChart c) {
    final s = c.solar;
    final l = c.lunar;
    final other = c.profile.lunar
        ? '양력 ${s.year}년 ${s.month}월 ${s.day}일'
        : (l == null
              ? null
              : '음력 ${l.year}년 ${l.leap ? '윤' : ''}${l.month}월 ${l.day}일');
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: lacquerPanel(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (other != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                other,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: SajuColors.inkSoft,
                ),
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final pos in PillarPos.values)
                Column(
                  children: [
                    Text(
                      pos.label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: SajuColors.gold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    c.pillars.at(pos) == null
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Text(
                              '?',
                              textScaler: TextScaler.noScaling,
                              style: hanjaStyle(26, color: SajuColors.inkFaint),
                            ),
                          )
                        : GanjiStack(c.pillars.at(pos)!, size: 26),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

String _two(int v) => v.toString().padLeft(2, '0');
