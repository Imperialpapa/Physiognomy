import 'package:web/web.dart' as web;

import 'profile_store.dart';
import 'saju.dart';

const _key = 'gisaek.saju.profile';

/// 브라우저의 localStorage 에 둔다.
/// 저장이 막힌 곳(시크릿 창 등)에서는 이번 방문 동안만 기억한다.
SajuProfileStore createBrowserStore() => _BrowserStore();

class _BrowserStore implements SajuProfileStore {
  final _memory = MemorySajuProfileStore();
  late final _local = StringSajuProfileStore(
    read: () async => web.window.localStorage.getItem(_key),
    write: (value) async {
      if (value == null) {
        web.window.localStorage.removeItem(_key);
      } else {
        web.window.localStorage.setItem(_key, value);
      }
    },
  );

  @override
  Future<SajuProfile?> load() async =>
      await _local.load() ?? await _memory.load();

  @override
  Future<void> save(SajuProfile profile) async {
    await _memory.save(profile);
    try {
      await _local.save(profile);
    } on Object {
      // 저장이 막혀 있다: 메모리에만 남긴다
    }
  }

  @override
  Future<void> clear() async {
    await _memory.clear();
    try {
      await _local.clear();
    } on Object {
      // 위와 같다
    }
  }
}
