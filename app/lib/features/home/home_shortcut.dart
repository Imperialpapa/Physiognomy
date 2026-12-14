import 'home_shortcut_stub.dart'
    if (dart.library.js_interop) 'home_shortcut_web.dart'
    as platform;

// 휴대폰 홈 화면에 바로가기를 만드는 일.
//
// 웹에서만 뜻이 있다 (폰 앱은 설치하면 아이콘이 생긴다). 브라우저가 설치 창을
// 내줄 수 있으면 그 창을 띄우고, 아니면 브라우저에 맞는 순서를 알려 준다.

/// 바로가기 만드는 순서가 브라우저마다 달라 안내를 나눈다.
enum ShortcutBrowser { iphone, samsung, chrome, other }

abstract class HomeShortcut {
  /// 바로가기를 만들 수 있는 곳인가 (웹).
  bool get supported;

  /// 이미 홈 화면의 바로가기로 열려 있는가.
  bool get standalone;

  /// 브라우저의 설치 창을 지금 띄울 수 있는가.
  bool get canPrompt;

  /// 설치 창을 띄운다. 받아들이면 true.
  Future<bool> prompt();

  ShortcutBrowser get browser;
}

/// 바로가기가 뜻이 없는 곳 (폰 앱, 테스트).
class NoHomeShortcut implements HomeShortcut {
  const NoHomeShortcut();

  @override
  bool get supported => false;

  @override
  bool get standalone => false;

  @override
  bool get canPrompt => false;

  @override
  Future<bool> prompt() async => false;

  @override
  ShortcutBrowser get browser => ShortcutBrowser.other;
}

/// 지금 돌고 있는 곳에 맞는 구현.
HomeShortcut createHomeShortcut() => platform.createHomeShortcut();

/// 브라우저 메뉴로 직접 바로가기를 만드는 순서.
List<String> shortcutSteps(ShortcutBrowser browser) => switch (browser) {
  ShortcutBrowser.iphone => const [
    '화면 아래의 공유 버튼(네모에서 화살표가 올라가는 모양)을 눌러요.',
    '목록을 내려 "홈 화면에 추가"를 골라요.',
    '오른쪽 위의 "추가"를 눌러요.',
  ],
  ShortcutBrowser.samsung => const [
    '화면 아래 오른쪽의 메뉴(줄 세 개)를 눌러요.',
    '"현재 페이지 추가"를 누르고 "홈 화면"을 골라요.',
    '"추가"를 눌러요.',
  ],
  ShortcutBrowser.chrome => const [
    '오른쪽 위의 메뉴(점 세 개)를 눌러요.',
    '"홈 화면에 추가"를 골라요.',
    '"설치" 또는 "추가"를 눌러요.',
  ],
  ShortcutBrowser.other => const [
    '휴대폰의 브라우저에서 이 주소를 열어요.',
    '브라우저 메뉴에서 "홈 화면에 추가" 또는 "앱 설치"를 골라요.',
  ],
};

/// 순서 아래에 덧붙이는 말.
String? shortcutNote(ShortcutBrowser browser) => switch (browser) {
  ShortcutBrowser.iphone => '아이폰에서는 바로가기로 처음 열 때 생년월일을 한 번 더 넣어야 할 수 있어요.',
  _ => null,
};
