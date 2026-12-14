import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'home_shortcut.dart';

// 브라우저가 주는 설치 기회(beforeinstallprompt)는 앱이 뜨기 전에 올 수 있어서
// web/index.html 의 짧은 스크립트가 window.gisaekInstall 에 맡아 둔다.

@JS('gisaekInstall')
external _InstallState? get _install;

extension type _InstallState._(JSObject _) implements JSObject {
  external _PromptEvent? get event;
  external set event(_PromptEvent? value);
}

extension type _PromptEvent._(JSObject _) implements JSObject {
  external JSAny? prompt();
  external JSPromise<_Choice> get userChoice;
}

extension type _Choice._(JSObject _) implements JSObject {
  external String get outcome;
}

HomeShortcut createHomeShortcut() => _WebHomeShortcut();

class _WebHomeShortcut implements HomeShortcut {
  @override
  bool get supported => true;

  @override
  bool get standalone {
    try {
      if (web.window.matchMedia('(display-mode: standalone)').matches) {
        return true;
      }
      // 아이폰의 사파리는 이 값으로 알려 준다
      final JSObject navigator = web.window.navigator;
      final value = navigator.getProperty<JSAny?>('standalone'.toJS);
      return value.isA<JSBoolean>() && (value as JSBoolean).toDart;
    } on Object {
      return false;
    }
  }

  @override
  bool get canPrompt => _install?.event != null;

  @override
  Future<bool> prompt() async {
    final install = _install;
    final event = install?.event;
    if (install == null || event == null) return false;
    // 설치 기회는 한 번만 쓸 수 있다
    install.event = null;
    try {
      event.prompt();
      final choice = await event.userChoice.toDart;
      return choice.outcome == 'accepted';
    } on Object {
      return false;
    }
  }

  @override
  ShortcutBrowser get browser {
    final navigator = web.window.navigator;
    final agent = navigator.userAgent;
    final apple =
        RegExp('iPhone|iPad|iPod').hasMatch(agent) ||
        (agent.contains('Macintosh') && navigator.maxTouchPoints > 1);
    if (apple) return ShortcutBrowser.iphone;
    if (agent.contains('SamsungBrowser')) return ShortcutBrowser.samsung;
    if (agent.contains('Android')) return ShortcutBrowser.chrome;
    return ShortcutBrowser.other;
  }
}
