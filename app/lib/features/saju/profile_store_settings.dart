import '../../core/reading_store.dart';
import 'profile_store.dart';
import 'saju.dart';

/// 폰에서 쓰는 저장소: 측정 기록과 같은 폴더의 `settings.json` 에 둔다.
/// (기록을 "모두 지우기" 해도 설정은 남는다. 생년월일은 사주 화면에서 따로 지운다)
class SettingsSajuProfileStore implements SajuProfileStore {
  SettingsSajuProfileStore(this.store);

  final ReadingStore store;

  static const _key = 'saju';

  @override
  Future<SajuProfile?> load() async =>
      SajuProfile.fromJson(await store.loadSetting(_key));

  @override
  Future<void> save(SajuProfile profile) =>
      store.saveSetting(_key, profile.toJson());

  @override
  Future<void> clear() => store.saveSetting(_key, null);
}
