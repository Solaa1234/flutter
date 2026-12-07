import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:test_test/models/art_assets.dart';
import 'package:test_test/models/card_model.dart';
import 'package:test_test/models/card_repository.dart';
import 'package:test_test/screens/boss_selection_screen.dart';
import 'package:test_test/screens/raid_deck_screen.dart';
import 'package:test_test/services/sound_service.dart';
import 'package:test_test/widgets/oltrite_boss_stage.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await CardRepository().load();
  });

  test('모든 직업 × 속성 조합 카드 에셋과 보스 및 오디오 에셋이 정상 로드되어야 함', () async {
    final bossBytes = await rootBundle.load(ArtAssets.bossOltrite);
    expect(bossBytes.lengthInBytes, greaterThan(0));
    final chimeraBytes = await rootBundle.load(ArtAssets.bossChimeraDragon);
    expect(chimeraBytes.lengthInBytes, greaterThan(0));
    final windBytes = await rootBundle.load(ArtAssets.bossWindDragon);
    expect(windBytes.lengthInBytes, greaterThan(0));
    final chunhyangBytes = await rootBundle.load(ArtAssets.bossChunhyang);
    expect(chunhyangBytes.lengthInBytes, greaterThan(0));

    final bgmBytes = await rootBundle.load(SoundService.bgmBattleAsset);
    expect(bgmBytes.lengthInBytes, greaterThan(44));
    for (final sfx in SfxType.values) {
      final sfxBytes = await rootBundle.load(SoundService.assetPathFor(sfx));
      expect(
        sfxBytes.lengthInBytes,
        greaterThan(44),
        reason: 'Failed to load ${SoundService.assetPathFor(sfx)}',
      );
    }

    for (final job in JobClass.values) {
      final jobBytes = await rootBundle.load(ArtAssets.jobPortraitPath(job));
      expect(jobBytes.lengthInBytes, greaterThan(0));
      final fullJobBytes = await rootBundle.load(ArtAssets.jobFullPortraitPath(job));
      expect(fullJobBytes.lengthInBytes, greaterThan(0));

      for (final attr in CardAttribute.values) {
        final dummy = CardModel(
          id: 'test_${job.name}_${attr.name}',
          name: '테스트',
          cost: 2,
          attribute: attr,
          job: job,
          value: 1000,
        );
        final path = ArtAssets.cardArtPath(dummy);
        final bytes = await rootBundle.load(path);
        expect(bytes.lengthInBytes, greaterThan(0), reason: 'Failed to load $path');
      }
    }
  });

  testWidgets('BossSelectionScreen 단일 MVP 보스 렌더링 및 덱 편성 이동 검증', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: BossSelectionScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('동화형 올트리트'), findsOneWidget);
    expect(find.text('콩나무 [무기] (바람)'), findsOneWidget);
    expect(find.text('본체 [올트리트] (불)'), findsOneWidget);
    expect(find.text('하프 [방패] (불)'), findsOneWidget);
    expect(find.byType(OltriteBossStage), findsOneWidget);

    // 보스 선택 화면 MENU 버튼 탭 시 메뉴 다이얼로그 표시
    await tester.tap(find.text('MENU'));
    await tester.pumpAndSettle();
    expect(find.text('괴리성 밀리언 아서 메뉴 (MVP)'), findsOneWidget);
    expect(find.text('로비(거점)로 돌아가기'), findsOneWidget);
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();
    expect(find.text('괴리성 밀리언 아서 메뉴 (MVP)'), findsNothing);

    await tester.tap(find.text('덱 편성 후 출격'));
    await tester.pumpAndSettle();

    expect(find.byType(RaidDeckScreen), findsOneWidget);

    // 덱 편성 화면 MENU 버튼 탭 시 메뉴 다이얼로그 표시
    await tester.tap(find.text('MENU'));
    await tester.pumpAndSettle();
    expect(find.text('괴리성 밀리언 아서 메뉴 (MVP)'), findsOneWidget);
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();
  });
}
