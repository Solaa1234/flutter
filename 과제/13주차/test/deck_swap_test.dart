import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:test_test/models/card_repository.dart';
import 'package:test_test/screens/raid_deck_screen.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await CardRepository().load();
  });

  testWidgets('덱 카드 우상단 X 버튼 터치 시 덱에서 카드 제거 검증', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: RaidDeckScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('10 / 10장'), findsOneWidget);

    final closeButtons = find.byIcon(Icons.close);
    expect(closeButtons, findsWidgets);

    await tester.tap(closeButtons.first);
    await tester.pumpAndSettle();

    expect(find.text('9 / 10장'), findsOneWidget);
    expect(find.text('카드 추가'), findsOneWidget);
  });

  testWidgets('카드 추가 슬롯 탭 시 교체 모달 열림 및 속성 필터/장착/해제 검증', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: RaidDeckScreen(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('카드 추가'));
    await tester.pumpAndSettle();

    expect(find.textContaining('덱 카드'), findsOneWidget);
    expect(find.text('속성 필터: '), findsOneWidget);
    expect(find.text('전체'), findsOneWidget);
    expect(find.text('불'), findsOneWidget);
    expect(find.text('바람'), findsOneWidget);
    expect(find.text('물'), findsOneWidget);
    expect(find.text('등급 필터: '), findsOneWidget);
    expect(find.text('전체 등급'), findsOneWidget);
    expect(find.text('UR'), findsWidgets);
    expect(find.text('SR'), findsWidgets);

    expect(find.byType(Scrollbar), findsOneWidget);

    expect(find.text('해제'), findsWidgets);
    expect(find.text('장착'), findsWidgets);

    await tester.tap(find.text('UR').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('전체 등급'));
    await tester.pumpAndSettle();
    expect(find.text('해제'), findsWidgets);

    await tester.tap(find.byIcon(Icons.close).last);
    await tester.pumpAndSettle();

    expect(find.text('속성 필터: '), findsNothing);
  });

  testWidgets('로비에서 진입 시 레이드 시작 대신 돌아가기 버튼 표시 검증', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: RaidDeckScreen(isFromLobby: true),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('레이드 시작'), findsNothing);

    expect(find.text('돌아가기'), findsOneWidget);
    expect(find.text('덱 편집'), findsOneWidget);
  });

  testWidgets('덱 편성 카드 길게 클릭 시 세부정보 다이얼로그 및 버튼 동작 검증', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: RaidDeckScreen(),
      ),
    );
    await tester.pumpAndSettle();

    final leaderTile = find.text('LEADER');
    expect(leaderTile, findsOneWidget);
    await tester.longPress(leaderTile);
    await tester.pumpAndSettle();

    expect(find.text('스킬'), findsOneWidget);
    expect(find.text('통상'), findsOneWidget);
    expect(find.text('각성'), findsOneWidget);
    expect(find.text('보너스 패러미터'), findsOneWidget);
    expect(find.text('보호설정'), findsOneWidget);
    expect(find.text('돌아가기'), findsOneWidget);

    await tester.tap(find.text('보호설정'));
    await tester.pumpAndSettle();
    expect(find.text('보호해제'), findsOneWidget);

    await tester.tap(find.text('캐릭터\n세부'));
    await tester.pumpAndSettle();
    expect(find.text('캐릭터 세부 정보'), findsOneWidget);
    expect(find.text('카드 설명'), findsOneWidget);

    await tester.tap(find.text('돌아가기'));
    await tester.pumpAndSettle();
    expect(find.text('캐릭터 세부 정보'), findsNothing);
  });
}
