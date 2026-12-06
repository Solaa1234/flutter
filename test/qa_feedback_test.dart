import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:test_test/engine/combat_engine.dart';
import 'package:test_test/models/art_assets.dart';
import 'package:test_test/models/boss_model.dart';
import 'package:test_test/models/card_model.dart';
import 'package:test_test/models/card_repository.dart';
import 'package:test_test/screens/battle_screen.dart';
import 'package:test_test/screens/lobby_screen.dart';
import 'package:test_test/screens/raid_deck_screen.dart';
import 'package:test_test/services/game_save_service.dart';
import 'package:test_test/services/sound_service.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await CardRepository().load();
  });

  setUp(() {
    GameSaveService().resetInMemory();
  });

  testWidgets('로비 튜토리얼 버튼으로 6단계 초보자 가이드를 끝까지 진행할 수 있다', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: LobbyScreen(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    // 로비 좌측 튜토리얼 버튼 확인 및 탭 (로비 글로우 무한 애니메이션으로 pump 사용)
    final tutorialBtn = find.byKey(const Key('lobby_tutorial_button'));
    expect(tutorialBtn, findsOneWidget);
    await tester.tap(tutorialBtn);
    await tester.pump(const Duration(milliseconds: 250));

    // STEP 1 확인
    expect(find.textContaining('STEP 1 / 6'), findsOneWidget);

    // 다음 버튼을 5번 눌러 STEP 6까지 이동
    for (var step = 2; step <= 6; step++) {
      await tester.tap(find.text('다음'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.textContaining('STEP $step / 6'), findsOneWidget);
    }

    // 마지막 단계에서 '튜토리얼 완료'로 닫기
    await tester.tap(find.text('튜토리얼 완료'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('STEP 6 / 6'), findsNothing);
  });

  testWidgets('덱 일괄 편성 모달에서 창이 닫히지 않고 연속 장착·해제할 수 있다', (tester) async {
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

    // 일괄 편성 버튼 클릭
    final batchBtn = find.byKey(const Key('batch_deck_edit_button'));
    expect(batchBtn, findsOneWidget);
    await tester.tap(batchBtn);
    await tester.pumpAndSettle();

    expect(find.textContaining('덱 카드 일괄 편성'), findsOneWidget);
    expect(find.text('장착: 10 / 10장'), findsOneWidget);

    // 리더 외 해제 클릭 -> 1 / 10장으로 변경되고 모달 유지
    await tester.tap(find.byKey(const Key('modal_clear_sub_cards_button')));
    await tester.pumpAndSettle();
    expect(find.text('장착: 1 / 10장'), findsOneWidget);

    // 미장착 카드 2장을 연속으로 장착해도 모달이 닫히지 않음
    final equipButtons = find.text('장착');
    expect(equipButtons, findsWidgets);

    await tester.tap(equipButtons.first);
    await tester.pumpAndSettle();
    expect(find.text('장착: 2 / 10장'), findsOneWidget);
    expect(find.textContaining('덱 카드 일괄 편성'), findsOneWidget);

    await tester.tap(find.text('장착').first);
    await tester.pumpAndSettle();
    expect(find.text('장착: 3 / 10장'), findsOneWidget);
    expect(find.textContaining('덱 카드 일괄 편성'), findsOneWidget);

    // 편성 완료 버튼으로 모달 닫기 후 메인 화면에 3 / 10장 반영 확인
    await tester.tap(find.byKey(const Key('modal_batch_done_button')));
    await tester.pumpAndSettle();
    expect(find.text('3 / 10장'), findsOneWidget);
  });

  testWidgets('전투 화면 가이드 버튼 및 손패 카드 정보(i) 버튼이 정상 동작한다', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final decks = <JobClass, List<CardModel>>{
      for (final job in JobClass.values)
        job: CardModel.buildRecommendedDeck(CardModel.getCardPoolByJob(job)),
    };

    await tester.pumpWidget(
      MaterialApp(
        home: BattleScreen(equippedDecks: decks),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    // 손패 카드 원클릭 상세(i) 아이콘 존재 및 클릭 시 상세 모달 표시 검증
    final infoIcons = find.byIcon(Icons.info_outline);
    expect(infoIcons, findsWidgets);
    await tester.tap(infoIcons.first);
    await tester.pumpAndSettle();
    expect(find.text('닫기'), findsOneWidget);
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();

    // 상단 가이드 버튼 클릭 시 튜토리얼 열림 검증
    final battleGuideBtn = find.byKey(const Key('battle_tutorial_button'));
    expect(battleGuideBtn, findsOneWidget);
    await tester.tap(battleGuideBtn);
    await tester.pumpAndSettle();
    expect(find.textContaining('STEP 1 / 6'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('카드 사용 우선순위는 버프=힐 > 디버프 > 딜 순서로 정산된다', () {
    List<CardModel> buildRoleDeck(
      JobClass job,
      bool Function(CardModel) predicate,
    ) {
      final pool = CardModel.getCardPoolByJob(job);
      final matched = pool.where((c) => c.cost <= 3 && predicate(c)).toList();
      // 10장 모두 3코스트 이하 해당 역할 카드로 채워 셔플과 무관하게 결정적 검증 보장
      return List.generate(10, (i) => matched[i % matched.length]);
    }

    final decks = <JobClass, List<CardModel>>{
      JobClass.mercenary: buildRoleDeck(JobClass.mercenary, (c) => c.isAttackCard),
      JobClass.thief: buildRoleDeck(JobClass.thief, (c) => c.isDebuffCard),
      JobClass.bard: buildRoleDeck(JobClass.bard, (c) => c.isHealCard),
      JobClass.wealthy: buildRoleDeck(JobClass.wealthy, (c) => c.isDefenseCard),
    };
    final engine = CombatEngine(
      decks: decks,
      boss: BossModel.createOltrite(),
    );

    // 4직업 모두 3코스트 이하 카드 1장씩 선택 (용병: 딜, 도적: 디버프, 가희: 힐, 부호: 버프)
    final mercCard = engine.party[JobClass.mercenary]!.hand
        .firstWhere((c) => c.cost <= 3 && c.isAttackCard);
    final thiefCard = engine.party[JobClass.thief]!.hand
        .firstWhere((c) => c.cost <= 3 && c.isDebuffCard);
    final bardCard = engine.party[JobClass.bard]!.hand
        .firstWhere((c) => c.cost <= 3 && c.isHealCard);
    final wealthyCard = engine.party[JobClass.wealthy]!.hand
        .firstWhere((c) => c.cost <= 3 && c.isDefenseCard);

    expect(CombatEngine.actionPriority(wealthyCard), equals(0));
    expect(CombatEngine.actionPriority(bardCard), equals(0));
    expect(CombatEngine.actionPriority(thiefCard), equals(1));
    expect(CombatEngine.actionPriority(mercCard), equals(2));

    // 일부러 딜 -> 디버프 -> 힐 -> 버프 역순으로 선택
    expect(engine.selectCard(JobClass.mercenary, mercCard), isTrue);
    expect(engine.selectCard(JobClass.thief, thiefCard), isTrue);
    expect(engine.selectCard(JobClass.bard, bardCard, targetAlly: JobClass.mercenary), isTrue);
    expect(engine.selectCard(JobClass.wealthy, wealthyCard, targetAlly: JobClass.wealthy), isTrue);

    final report = engine.resolveTurn();
    final priorities =
        report.actions.map((a) => CombatEngine.actionPriority(a.card)).toList();
    expect(priorities, equals([0, 0, 1, 2]));
  });

  testWidgets('단일 보스전에서도 적을 선택해야 공격 카드가 사용되고 공격 효과음이 재생된다', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SoundService().playedSfxLog.clear();
    final mercAttackPool = CardModel.getCardPoolByJob(JobClass.mercenary)
        .where((c) => c.cost <= 3 && c.isAttackCard)
        .toList();
    final decks = <JobClass, List<CardModel>>{
      for (final job in JobClass.values)
        job: job == JobClass.mercenary
            ? List.generate(10, (i) => mercAttackPool[i % mercAttackPool.length])
            : CardModel.getCardPoolByJob(job).take(10).toList(),
    };

    await tester.pumpWidget(
      MaterialApp(
        home: BattleScreen(
          equippedDecks: decks,
          bossId: BossId.windDragon,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 적을 선택하지 않고 3코스트 이하 공격 카드 클릭 -> 적 타겟 선택 안내 배너 표시, 아직 READY 아님
    final cards = find.byType(AnimatedContainer);
    for (var i = 0; i < cards.evaluate().length; i++) {
      await tester.tap(cards.at(i));
      await tester.pumpAndSettle();
      if (find.textContaining('공격할 적(보스)').evaluate().isNotEmpty) {
        break;
      }
    }
    expect(find.byKey(const Key('target_selection_prompt')), findsOneWidget);
    expect(find.textContaining('공격할 적(보스)'), findsWidgets);
    expect(find.text('READY'), findsNothing);

    // 단일 보스 체력바 클릭 -> 즉시 카드 선택 확정(READY) + attack 효과음 재생
    await tester.tap(find.byKey(const Key('boss_hp_bar_body')));
    await tester.pumpAndSettle();
    expect(find.text('READY'), findsOneWidget);
    expect(SoundService().playedSfxLog.contains(SfxType.attack), isTrue);
  });

  testWidgets('힐/버프 카드 사용 시 아군 선택 안내가 뜨고 아군 클릭 시 적용 및 힐 효과음이 재생된다', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SoundService().playedSfxLog.clear();
    final bardHealPool = CardModel.getCardPoolByJob(JobClass.bard)
        .where((c) => c.cost <= 3 && c.isHealCard)
        .toList();
    final decks = <JobClass, List<CardModel>>{
      for (final job in JobClass.values)
        job: job == JobClass.bard
            ? List.generate(10, (i) => bardHealPool[i % bardHealPool.length])
            : CardModel.getCardPoolByJob(job).take(10).toList(),
    };

    await tester.pumpWidget(
      MaterialApp(
        home: BattleScreen(
          equippedDecks: decks,
          initialPlayerJob: JobClass.bard,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 아군을 선택하지 않고 가희 힐 카드 클릭 -> 아군 선택 안내 표시
    final cards = find.byType(AnimatedContainer);
    for (var i = 0; i < cards.evaluate().length; i++) {
      await tester.tap(cards.at(i));
      await tester.pumpAndSettle();
      if (find.byKey(const Key('target_selection_prompt')).evaluate().isNotEmpty) {
        break;
      }
    }
    expect(find.byKey(const Key('target_selection_prompt')), findsOneWidget);
    expect(find.textContaining('적용할 아군을 좌측에서 클릭해 선택하세요'), findsOneWidget);

    // 좌측 아군(용병) 클릭 -> 즉시 힐 카드 선택 확정 + heal 효과음 재생
    await tester.tap(find.byKey(const Key('ally_slot_mercenary')));
    await tester.pumpAndSettle();
    expect(find.text('READY'), findsOneWidget);
    expect(SoundService().playedSfxLog.contains(SfxType.heal), isTrue);
  });

  testWidgets('덱 필터 미선택 칩이 어두운 배경을 가지며 카드가 레어도 낮은 순으로 정렬된다', (tester) async {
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

    await tester.tap(find.byKey(const Key('batch_deck_edit_button')));
    await tester.pumpAndSettle();

    // 모든 ChoiceChip이 흰 배경이 아닌 어두운 배경색을 지정했는지 확인
    final chips = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip));
    for (final chip in chips) {
      expect(chip.backgroundColor, equals(const Color(0xFF2B2F3C)));
    }

    // 등급 필터 순서가 낮은 등급(SR)부터 UR, MR까지 포함되고 N/HN(☆2)/R은 제외되는지 확인
    expect(find.widgetWithText(ChoiceChip, '☆2'), findsNothing);
    expect(find.widgetWithText(ChoiceChip, 'R'), findsNothing);
    final srX = tester.getTopLeft(find.widgetWithText(ChoiceChip, 'SR')).dx;
    final urX = tester.getTopLeft(find.widgetWithText(ChoiceChip, 'UR')).dx;
    final mrChip = find.widgetWithText(ChoiceChip, 'MR');
    expect(mrChip, findsOneWidget);
    final mrX = tester.getTopLeft(mrChip).dx;
    expect(srX, lessThan(urX));
    expect(urX, lessThan(mrX));

    // SR/UR/MR 레어도 정렬 가중치 및 재설정된 CP(50 CP 체계: SR 2 / UR 5 / MR 8) 검증
    const srCard = CardModel(
      id: 't_sr',
      name: 'SR테스트',
      cost: 2,
      attribute: CardAttribute.fire,
      job: JobClass.mercenary,
      value: 3000,
    );
    const urCard = CardModel(
      id: 't_ur',
      name: 'UR테스트',
      cost: 3,
      attribute: CardAttribute.fire,
      job: JobClass.mercenary,
      value: 5000,
      rarity: 'UR',
    );
    const mrCard = CardModel(
      id: 't_mr',
      name: 'MR테스트',
      cost: 3,
      attribute: CardAttribute.fire,
      job: JobClass.mercenary,
      value: 7000,
      rarity: 'MR',
    );
    expect(CardModel.maxDeckCost, equals(50));
    expect(srCard.rarityOrder, lessThan(urCard.rarityOrder));
    expect(urCard.rarityOrder, lessThan(mrCard.rarityOrder));
    expect(srCard.deckCost, equals(2));
    expect(urCard.deckCost, equals(5));
    expect(mrCard.deckCost, equals(8));

    // 전 직업 카드 풀에 N/HN/☆2/R 레어도가 존재하지 않는지 검증
    const forbiddenRarities = {'N', 'HN', '☆1', '☆2', 'R'};
    for (final job in JobClass.values) {
      final pool = CardModel.getCardPoolByJob(job);
      expect(
        pool.where((c) => forbiddenRarities.contains(c.rarity)),
        isEmpty,
      );
    }
  });

  testWidgets('로비 게임 종료 버튼 클릭 시 확인 다이얼로그가 정상 표시된다', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: LobbyScreen(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final exitBtn = find.byKey(const Key('lobby_exit_button'));
    expect(exitBtn, findsOneWidget);
    await tester.tap(exitBtn);
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.textContaining('정말 게임을 종료하시겠습니까?'), findsOneWidget);
    expect(find.byKey(const Key('confirm_exit_game_button')), findsOneWidget);

    await tester.tap(find.text('취소'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('정말 게임을 종료하시겠습니까?'), findsNothing);
  });

  testWidgets('덱 편성 효과 필터(공격/디버프/버프/힐) 칩이 정상 동작한다', (tester) async {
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

    await tester.tap(find.byKey(const Key('batch_deck_edit_button')));
    await tester.pumpAndSettle();

    expect(find.text('효과 필터: '), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, '전체 효과'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, '공격(딜)'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, '디버프'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, '버프'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, '힐'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, '공격(딜)'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('medallion_card_grid')), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, '전체 효과'));
    await tester.pumpAndSettle();

    // 원작 5열 메달 UI 주요 요소 및 사용 코스트 오름차순/내림차순 정렬 검증
    expect(find.text('정렬방식'), findsOneWidget);
    expect(find.text('결정'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, '코스트 ↑'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, '코스트 ↓'), findsOneWidget);

    // 코스트 오름차순(↑) 탭 -> 첫 번째 카드 코스트가 내림차순(↓) 첫 번째 카드 코스트보다 작아야 함
    final gridFinder = find.byKey(const Key('medallion_card_grid'));
    await tester.tap(find.widgetWithText(ChoiceChip, '코스트 ↑'));
    await tester.pumpAndSettle();
    expect(find.text('코스트 낮은순'), findsOneWidget);
    final ascTexts = tester
        .widgetList<Text>(
          find.descendant(of: gridFinder, matching: find.textContaining('AP ')),
        )
        .map((t) => int.parse(t.data!.replaceAll('AP ', '').trim()))
        .toList();
    expect(ascTexts, isNotEmpty);
    final firstAscCost = ascTexts.first;

    await tester.tap(find.widgetWithText(ChoiceChip, '코스트 ↓'));
    await tester.pumpAndSettle();
    expect(find.text('코스트 높은순'), findsOneWidget);
    final descTexts = tester
        .widgetList<Text>(
          find.descendant(of: gridFinder, matching: find.textContaining('AP ')),
        )
        .map((t) => int.parse(t.data!.replaceAll('AP ', '').trim()))
        .toList();
    expect(descTexts, isNotEmpty);
    final firstDescCost = descTexts.first;
    expect(firstAscCost, lessThan(firstDescCost));
  });

  testWidgets('사운드 세부 설정 다이얼로그에서 BGM과 SFX를 독립적으로 조절할 수 있다', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final decks = <JobClass, List<CardModel>>{
      for (final job in JobClass.values)
        job: CardModel.getCardPoolByJob(job).take(10).toList(),
    };

    await tester.pumpWidget(
      MaterialApp(
        home: BattleScreen(equippedDecks: decks),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    // 상단 사운드 설정 버튼 탭 -> 세부 설정 다이얼로그 열림
    await tester.tap(find.byKey(const Key('sound_toggle_button')));
    await tester.pumpAndSettle();

    expect(find.text('사운드 세부 설정'), findsOneWidget);
    expect(find.byKey(const Key('bgm_volume_slider')), findsOneWidget);
    expect(find.byKey(const Key('sfx_volume_slider')), findsOneWidget);
    expect(find.byKey(const Key('bgm_enable_switch')), findsOneWidget);
    expect(find.byKey(const Key('sfx_enable_switch')), findsOneWidget);

    // BGM 스위치만 끄고 SFX는 유지되는지 독립성 검증
    final initialSfx = SoundService().sfxEnabled;
    await tester.tap(find.byKey(const Key('bgm_enable_switch')));
    await tester.pumpAndSettle();
    expect(SoundService().bgmEnabled, isFalse);
    expect(SoundService().sfxEnabled, equals(initialSfx));

    // 복구 및 닫기
    await tester.tap(find.byKey(const Key('bgm_enable_switch')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
  });

  testWidgets('전투 시작 시 턴 페이즈 중앙 배너와 원작 스타일 상성 다이어그램이 표시된다', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final decks = <JobClass, List<CardModel>>{
      for (final job in JobClass.values)
        job: CardModel.getCardPoolByJob(job).take(10).toList(),
    };

    await tester.pumpWidget(
      MaterialApp(
        home: BattleScreen(equippedDecks: decks),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    // 1턴 시작 중앙 페이즈 배너 및 상성 다이어그램 확인
    expect(find.byKey(const Key('turn_phase_banner')), findsOneWidget);
    expect(find.text('PLAYER TURN START'), findsOneWidget);
    expect(find.byKey(const Key('attribute_affinity_chart')), findsOneWidget);

    // 1초 후 자동 소멸 확인
    await tester.pump(const Duration(milliseconds: 950));
    expect(find.byKey(const Key('turn_phase_banner')), findsNothing);
  });

  test('각성 전 카드 스킬 파싱 결과와 카드별 개별 이미지 자동 매핑이 정상 동작한다', () {
    final mercCards = CardModel.getCardPoolByJob(JobClass.mercenary);
    final itel = mercCards.firstWhere((c) => c.name == '지원형 이텔');
    final gaheris = mercCards.firstWhere((c) => c.name == '제2형 가헤리스');

    // 1. 지원형 이텔: 순수 공격 버프 스킬 파싱 및 우선순위 0 검증
    expect(itel.isSelfBuffCard, isTrue);
    expect(itel.isAllyTargetCard, isTrue);
    expect(CombatEngine.actionPriority(itel), equals(0));

    // 2. 제2형 가헤리스: 공격 카드 판별 및 실제 수치 반영 검증
    expect(gaheris.value, greaterThan(0));
    expect(gaheris.isAttackCard, isTrue);

    // 3. 카드별 개별 이미지(전신 우선, 없으면 _icon) 자동 우선 매핑 검증
    ArtAssets.registerCardImagePathsForTest([
      'assets/images/cards/${gaheris.id}.png',
    ]);
    addTearDown(() => ArtAssets.registerCardImagePathsForTest(const []));

    expect(
      ArtAssets.cardArtPath(gaheris),
      equals('assets/images/cards/${gaheris.id}.png'),
    );
    expect(ArtAssets.fallbackTintColor(gaheris), isNull);
    expect(ArtAssets.isIconOnlyCard(gaheris), isFalse);
    // 개별 이미지가 미등록된 경우 직업×속성 대표 이미지로 폴백
    expect(
      ArtAssets.cardArtPath(itel),
      equals('assets/images/card_mercenary_fire.jpg'),
    );
  });

  test('각성 전 단일 마스터 풀(1,737장) 로드 및 중복·일본어 0건 검증', () {
    final mercCards = CardModel.getCardPoolByJob(JobClass.mercenary);
    final wealthyCards = CardModel.getCardPoolByJob(JobClass.wealthy);
    final thiefCards = CardModel.getCardPoolByJob(JobClass.thief);
    final bardCards = CardModel.getCardPoolByJob(JobClass.bard);

    final gmMerc =
        mercCards.where((c) => c.id.startsWith('mercenary_gm_')).toList();
    final gmWealthy =
        wealthyCards.where((c) => c.id.startsWith('wealthy_gm_')).toList();
    final gmThief =
        thiefCards.where((c) => c.id.startsWith('thief_gm_')).toList();
    final gmBard =
        bardCards.where((c) => c.id.startsWith('bard_gm_')).toList();
    final gmCommon =
        wealthyCards.where((c) => c.id.startsWith('common_gm_')).toList();

    // 각성 후(상위 진화체) 및 구버전 중복 제거 후 총 1,737장 검증
    expect(gmMerc.length, equals(427));
    expect(gmWealthy.length, equals(415));
    expect(gmThief.length, equals(426));
    expect(gmBard.length, equals(423));
    expect(gmCommon.length, equals(46));
    expect(gmCommon.every((c) => c.isCommon && c.cost <= 6), isTrue);

    final sampleGm = gmMerc.first;
    ArtAssets.registerCardImagePathsForTest([
      'assets/images/cards/${sampleGm.id}_icon.jpg',
    ]);
    addTearDown(() => ArtAssets.registerCardImagePathsForTest(const []));

    expect(
      ArtAssets.cardArtPath(sampleGm),
      equals('assets/images/cards/${sampleGm.id}_icon.jpg'),
    );
    expect(ArtAssets.isIconOnlyCard(sampleGm), isTrue);
    expect(
      ArtAssets.representativeArtPath(sampleGm),
      startsWith('assets/images/card_mercenary_'),
    );

    // 전 직업 모든 카드: 중복 이름 0건, 일본어 0건, [UR] 꼬리표 0건 검증
    final jpPattern = RegExp(r'[\u3040-\u30ff\u4e00-\u9fff]');
    for (final job in JobClass.values) {
      final pool = CardModel.getCardPoolByJob(job);
      final jobOnly = pool.where((c) => !c.isCommon).toList();
      final uniqueNames = jobOnly.map((c) => c.name.replaceAll(' ', '')).toSet();
      expect(uniqueNames.length, equals(jobOnly.length));
      expect(pool.where((c) => jpPattern.hasMatch(c.name)), isEmpty);
      expect(pool.where((c) => jpPattern.hasMatch(c.effect)), isEmpty);
      expect(
        pool.where((c) => c.fullTitle != null && jpPattern.hasMatch(c.fullTitle!)),
        isEmpty,
      );
      expect(pool.where((c) => c.name.contains('[UR]')), isEmpty);
    }
  });
}
