import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:test_test/main.dart';
import 'package:test_test/models/card_repository.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await CardRepository().load();
  });

  testWidgets('로비 화면 정상 렌더링 스모크 테스트', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MyApp());
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('괴리성 밀리언 아서'), findsOneWidget);
    expect(find.text('중앙광장'), findsOneWidget);
    expect(find.text('센트럴 홀'), findsOneWidget);
    expect(find.text('퀘스트'), findsOneWidget);
    expect(find.text('아레나'), findsOneWidget);
    expect(find.text('거점'), findsOneWidget);
    expect(find.text('메뉴를 선택해 주세요'), findsOneWidget);
  });

  testWidgets('비정형 창 크기에서도 16:9 비율 유지 및 오버플로우 없음 검증', (tester) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MyApp());
    await tester.pump(const Duration(milliseconds: 100));

    final aspectBox = tester.getSize(find.byType(AspectRatio));
    expect(aspectBox.width, closeTo(800, 0.1));
    expect(aspectBox.height, closeTo(450, 0.1));
    expect(tester.takeException(), isNull);
  });
}
