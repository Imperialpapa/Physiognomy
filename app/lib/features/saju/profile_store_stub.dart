import 'profile_store.dart';

/// 웹이 아닌 곳에서는 브라우저 저장소가 없다.
SajuProfileStore createBrowserStore() => MemorySajuProfileStore();
