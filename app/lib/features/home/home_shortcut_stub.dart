import 'home_shortcut.dart';

/// 웹이 아닌 곳에서는 바로가기를 따로 만들 일이 없다.
HomeShortcut createHomeShortcut() => const NoHomeShortcut();
