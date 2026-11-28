import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gisaek/main.dart';

void main() {
  testWidgets('홈 화면이 뜨고 측정·관상·기록 버튼이 보인다', (tester) async {
    await tester.pumpWidget(const GisaekApp());
    await tester.pump();
    expect(find.text('기색'), findsOneWidget);
    expect(find.text('측정 시작'), findsOneWidget);
    expect(find.text('나의 관상'), findsOneWidget);
    expect(find.text('잘 찍는 방법'), findsOneWidget);
    // 테스트 환경에는 파일 저장소 플러그인이 없으므로 버튼은 비활성 상태여야 한다
    final button = tester.widget<FilledButton>(find.ancestor(
      of: find.text('측정 시작'),
      matching: find.byWidgetPredicate((w) => w is FilledButton),
    ));
    expect(button.onPressed, isNull);
  });
}
