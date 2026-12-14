import 'dart:convert';

import 'profile_store_stub.dart'
    if (dart.library.js_interop) 'profile_store_web.dart'
    as platform;
import 'saju.dart';

/// 생년월일시를 두는 곳. 기기 밖으로 보내지 않는다.
///
/// 폰에서는 측정 기록과 같은 폴더의 설정 파일에(홈 화면이 이어 준다),
/// 웹에서는 브라우저의 저장 공간에 둔다.
abstract class SajuProfileStore {
  Future<SajuProfile?> load();
  Future<void> save(SajuProfile profile);
  Future<void> clear();
}

/// 메모리에만 두는 저장소 (테스트, 그리고 저장 공간을 쓸 수 없을 때).
class MemorySajuProfileStore implements SajuProfileStore {
  MemorySajuProfileStore([this._profile]);

  SajuProfile? _profile;

  @override
  Future<SajuProfile?> load() async => _profile;

  @override
  Future<void> save(SajuProfile profile) async => _profile = profile;

  @override
  Future<void> clear() async => _profile = null;
}

/// 문자열 하나를 읽고 쓰는 곳 위에 얹은 저장소.
class StringSajuProfileStore implements SajuProfileStore {
  StringSajuProfileStore({required this.read, required this.write});

  final Future<String?> Function() read;

  /// null 을 쓰면 지운다.
  final Future<void> Function(String? value) write;

  @override
  Future<SajuProfile?> load() async {
    try {
      final raw = await read();
      return raw == null ? null : SajuProfile.fromJson(jsonDecode(raw));
    } on Object {
      return null; // 깨진 값은 없는 것으로 본다
    }
  }

  @override
  Future<void> save(SajuProfile profile) => write(jsonEncode(profile.toJson()));

  @override
  Future<void> clear() => write(null);
}

/// 웹 브라우저의 저장소 (localStorage). 웹이 아니면 메모리에만 둔다.
SajuProfileStore browserSajuProfileStore() => platform.createBrowserStore();
