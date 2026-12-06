import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:test_test/engine/combat_engine.dart';
import 'package:test_test/models/art_assets.dart';
import 'package:test_test/models/boss_model.dart';
import 'package:test_test/models/card_model.dart';
import 'package:test_test/models/card_repository.dart';
import 'package:test_test/screens/battle_screen.dart';
import 'package:test_test/screens/boss_selection_screen.dart';
import 'package:test_test/screens/raid_deck_screen.dart';
import 'package:test_test/services/game_save_service.dart';
import 'package:test_test/services/sound_service.dart';

void main() {
  late Map<JobClass, List<CardModel>> testDecks;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await CardRepository().load();
  });

  setUp(() {
    GameSaveService().resetInMemory();
    SoundService().sfxEnabled = true;
    SoundService().bgmEnabled = true;
    SoundService().clearTestLog();

    testDecks = {};
    for (final job in JobClass.values) {
      testDecks[job] = CardModel.getCardPoolByJob(job).take(10).toList();
    }
  });

  tearDown(() {
    GameSaveService().resetInMemory();
    SoundService().clearTestLog();
  });

  group('1. CardSkillSpec 파싱 검증', () {
    test('용병 광역 · 버프 · 크리티컬 · 턴수 · 체인 조건 파싱 검증', () {
      const aoeCritCard = CardModel(
        id: 'spec_merc_1',
        name: '광역 버프 검',
        cost: 4,
        attribute: CardAttribute.fire,
        job: JobClass.mercenary,
        value: 8000,
        rarity: 'UR',
        effect: '적 전체 물리 대미지',
        fullTitle:
            '스킬(각성) 폭열참  적 전체 / 물리 / 8,000의 화속성 대미지  자신 / 3턴 / 물리 대미지 상승, 크리티컬 확률 상승 [3체인 이상] 위력 상승 카드 설명 테스트',
      );

      final spec = aoeCritCard.skillSpec;
      expect(spec.isAoe, isTrue);
      expect(spec.attackBuffPercent, 0.15);
      expect(spec.critChanceBonus, 0.35);
      expect(spec.buffDurationTurns, 3);
      expect(spec.chainBonusThreshold, 3);
      expect(spec.tags, contains('전체'));
      expect(spec.tags, contains('공+15%'));
    });

    test('부호 고코스트/UR 지속 방어 및 가희 지원 힐 · 공용 카드 버프 파싱 검증', () {
      const wealthyUr = CardModel(
        id: 'spec_wealthy_ur',
        name: '성벽의 수호',
        cost: 4,
        attribute: CardAttribute.water,
        job: JobClass.wealthy,
        value: 7500,
        rarity: 'UR',
      );
      expect(wealthyUr.skillSpec.isMultiTurnDefense, isTrue);
      expect(wealthyUr.skillSpec.buffDurationTurns, 2);
      expect(wealthyUr.skillSpec.tags, contains('2T방어'));

      const bardUr = CardModel(
        id: 'spec_bard_ur',
        name: '축복의 성가',
        cost: 4,
        attribute: CardAttribute.wind,
        job: JobClass.bard,
        value: 7000,
        rarity: 'UR',
      );
      expect(bardUr.skillSpec.attackBuffPercent, 0.10);
      expect(bardUr.skillSpec.tags, contains('공지원'));

      const commonCard = CardModel(
        id: 'spec_common_1',
        name: '공용 지원',
        cost: 1,
        attribute: CardAttribute.fire,
        job: JobClass.mercenary,
        value: 2300,
        rarity: 'UR',
        isCommon: true,
        effect: '방어력 하락 지원',
      );
      expect(commonCard.skillSpec.attackBuffPercent, 0.08);
      expect(commonCard.skillSpec.defenseDownRate, 0.15);
    });
  });

  group('2. CombatEngine 고도화 전투 검증', () {
    test('광역 공격 시 파괴되지 않은 3개 부위 모두 피해를 입어야 함', () {
      final engine = CombatEngine(
        decks: testDecks,
        boss: BossModel.createOltrite(),
        random: Random(7),
      );

      const aoeCard = CardModel(
        id: 'aoe_test_card',
        name: '광역 시험격',
        cost: 3,
        attribute: CardAttribute.fire,
        job: JobClass.mercenary,
        value: 10000,
        rarity: 'UR',
        fullTitle: '스킬(각성) 대폭발  적 전체 / 물리 / 10,000의 화속성 대미지',
      );

      final merc = engine.party[JobClass.mercenary]!;
      merc.hand[0] = aoeCard;
      expect(engine.selectCard(JobClass.mercenary, aoeCard), isTrue);

      final beforeBody = engine.boss.body.currentHp;
      final beforeWeapon = engine.boss.weapon.currentHp;
      final beforeShield = engine.boss.shield.currentHp;

      final report = engine.resolveTurn();
      final aoeAction = report.actions.firstWhere((a) => a.card.id == aoeCard.id);

      expect(aoeAction.isAoe, isTrue);
      expect(engine.boss.body.currentHp, lessThan(beforeBody));
      expect(engine.boss.weapon.currentHp, lessThan(beforeWeapon));
      expect(engine.boss.shield.currentHp, lessThan(beforeShield));
    });

    test('지속 버프 및 디버프 부여 후 턴 경과에 따른 잔여 턴 차감 및 만료 검증', () {
      final engine = CombatEngine(
        decks: testDecks,
        boss: BossModel.createOltrite(),
        random: Random(99),
      );

      const buffCard = CardModel(
        id: 'buff_test_card',
        name: '버프 시험격',
        cost: 2,
        attribute: CardAttribute.water,
        job: JobClass.mercenary,
        value: 5000,
        rarity: 'UR',
        fullTitle:
            '스킬(각성) 격려참  적 개체 / 물리 / 5,000의 빙속성 대미지  2턴 / 물리 대미지 상승, 크리티컬 확률 상승, 방어력 하락',
      );
      const persistDefCard = CardModel(
        id: 'def_persist_card',
        name: '장기 수호',
        cost: 4,
        attribute: CardAttribute.water,
        job: JobClass.wealthy,
        value: 6000,
        rarity: 'UR',
      );

      final merc = engine.party[JobClass.mercenary]!;
      final wealthy = engine.party[JobClass.wealthy]!;
      merc.hand[0] = buffCard;
      wealthy.hand[0] = persistDefCard;
      // 1턴 AP 3이므로 cost 4 방어 카드를 위해 1턴은 버프 카드만 테스트 후 2턴에 방어 테스트
      expect(engine.selectCard(JobClass.mercenary, buffCard), isTrue);
      engine.resolveTurn();

      expect(engine.partyAttackBonusRate, closeTo(0.15, 0.001));
      expect(engine.partyCritChance, closeTo(0.45, 0.001));
      expect(engine.bossDefenseDownRate, closeTo(0.15, 0.001));

      // 2턴: 지속 방어 카드 사용 -> 2턴 종료 후 remainingTurns = 1로 3턴 유지
      wealthy.hand[0] = persistDefCard;
      expect(engine.selectCard(JobClass.wealthy, persistDefCard), isTrue);
      engine.resolveTurn();

      expect(engine.persistentPartyDefense, greaterThan(0));
      // 1턴의 2턴 지속 버프는 2·3턴까지 유효(remainingTurns 2 -> 1)
      expect(engine.partyAttackBonusRate, closeTo(0.15, 0.001));

      // 3턴 정산 시 1턴 버프와 2턴 지속 방어 버프 모두 만료됨
      engine.resolveTurn();
      expect(engine.partyAttackBonusRate, 0.0);
      expect(engine.persistentPartyDefense, 0);
    });

    test('치명타(isCritical) 버프 적용 시 크리티컬 타격이 정상 발동되어야 함', () {
      bool observedCritical = false;
      for (int seed = 0; seed < 15; seed++) {
        final engine = CombatEngine(
          decks: testDecks,
          boss: BossModel.createOltrite(),
          random: Random(seed),
        );
        const critCard = CardModel(
          id: 'crit_test_card',
          name: '필살의 일격',
          cost: 2,
          attribute: CardAttribute.water,
          job: JobClass.mercenary,
          value: 7000,
          rarity: 'UR',
          fullTitle: '스킬(각성) 일섬  적 개체 / 물리 / 크리티컬 확률 상승',
        );
        engine.party[JobClass.mercenary]!.hand[0] = critCard;
        engine.selectCard(JobClass.mercenary, critCard);
        final report = engine.resolveTurn();
        if (report.actions.any((a) => a.isCritical)) {
          observedCritical = true;
          break;
        }
      }
      expect(observedCritical, isTrue);
    });
  });

  group('3. BossModel.createChimeraDragon() 검증', () {
    test('키메라 드래곤의 3부위 속성 · HP · 배리어 · 패턴 · 부위 파괴 검증', () {
      final chimera = BossModel.createChimeraDragon();

      expect(chimera.id, BossId.chimeraDragon);
      expect(chimera.name, '키메라 드래곤');
      expect(chimera.baseAttack, 45000);
      expect(chimera.defenseReduction, closeTo(0.30, 0.001));

      expect(chimera.body.name, '본체 [키메라 드래곤]');
      expect(chimera.body.attribute, CardAttribute.water);
      expect(chimera.body.maxHp, 135000);

      expect(chimera.weapon.name, '화염 턱 [무기]');
      expect(chimera.weapon.attribute, CardAttribute.fire);
      expect(chimera.weapon.maxHp, 62000);

      expect(chimera.shield.name, '폭풍 날개 [방패]');
      expect(chimera.shield.attribute, CardAttribute.wind);
      expect(chimera.shield.maxHp, 52000);

      // 홀수 턴: 마법 전체 브레스, 짝수 턴: 물리 전체난동
      final p1 = chimera.getPatternForTurn(1);
      final p2 = chimera.getPatternForTurn(2);
      expect(p1.name, '인페르노 브레스');
      expect(p1.attackKind, BossAttackKind.magic);
      expect(p1.isAoe, isTrue);
      expect(p2.name, '키메라 대지 강타');
      expect(p2.attackKind, BossAttackKind.physical);
      expect(p2.isAoe, isTrue);

      // 무기 파괴 -> 단일 공격 전환 & 공격력 50% 감소
      chimera.weapon.takeDamage(chimera.weapon.maxHp);
      expect(chimera.isWeaponDestroyed, isTrue);
      expect(chimera.calculateTurnAttack(), 22500);
      expect(chimera.getPatternForTurn(1).isAoe, isFalse);

      // 방패 파괴 -> 경감률 0.0
      chimera.shield.takeDamage(chimera.shield.maxHp);
      expect(chimera.isShieldDestroyed, isTrue);
      expect(chimera.defenseReduction, 0.0);
    });

    test('1등급 윈드 드래곤 단일보스(파츠 없음) · 원작 턴별 패턴 · 질풍 공명 자가버프 검증', () {
      final wind = BossModel.createWindDragon();

      expect(wind.id, BossId.windDragon);
      expect(wind.name, '1등급 윈드 드래곤');
      expect(wind.isSinglePart, isTrue);
      expect(wind.parts.length, 1);
      expect(wind.baseAttack, 85000);
      expect(wind.defenseReduction, 0.0);
      expect(wind.isWeaponDestroyed, isFalse);
      expect(wind.isShieldDestroyed, isTrue);
      expect(wind.recommendedWeaknessAttributes, [CardAttribute.fire]);

      expect(wind.body.name, '본체 [윈드 드래곤]');
      expect(wind.body.attribute, CardAttribute.wind);
      expect(wind.body.maxHp, 280000);

      // 1턴: 물리 단일, 2턴: 질풍 공명 마법 전체, 3턴(5코): 1등급 질풍 브레스
      final p1 = wind.getPatternForTurn(1);
      final p2 = wind.getPatternForTurn(2);
      final p3 = wind.getPatternForTurn(3);
      expect(p1.name, '질풍의 갈고리 발톱');
      expect(p1.attackKind, BossAttackKind.physical);
      expect(p1.isAoe, isFalse);

      expect(p2.name, '폭풍 날개 공명 & 선풍');
      expect(p2.attackKind, BossAttackKind.magic);
      expect(p2.isAoe, isTrue);

      expect(p3.name, '1등급 질풍 브레스');
      expect(p3.attackKind, BossAttackKind.magic);
      expect(p3.isAoe, isTrue);
      expect(p3.patternMultiplier, 1.20);

      // 카드 환경 밸런스 검증: 질풍 공명 1중첩 시 3턴 브레스 = 112,200
      wind.increaseSelfBuffStack();
      expect((wind.calculateTurnAttack() * p3.patternMultiplier).round(), 112200);

      // CombatEngine 연동: 짝수 턴(2턴) 실행 시 selfBuffStack 증가 & 단일보스라 부위파괴 이벤트 미발생
      final engine = CombatEngine(
        decks: testDecks,
        boss: BossModel.createWindDragon(),
        random: Random(12),
      );
      final report1 = engine.resolveTurn(); // 1턴 종료 -> 2턴 진입
      expect(report1.partDestroyedEvents, isEmpty);
      expect(engine.boss.selfBuffStack, 0);

      final report2 = engine.resolveTurn(); // 2턴(짝수) 실행 -> 질풍 공명 자가버프 +1
      expect(engine.boss.selfBuffStack, 1);
      expect(report2.logs.any((l) => l.contains('[질풍 공명!]')), isTrue);
    });

    test('보스 약점 속성 기반 추천 덱 편성 검증 (윈드 드래곤->불 / 키메라->바람·물)', () {
      final wind = BossModel.createWindDragon();
      final chimera = BossModel.createChimeraDragon();

      // 1. 윈드 드래곤(풍속성 -> 불 약점) 추천 덱
      final mercPool = CardModel.getCardPoolByJob(JobClass.mercenary);
      final windMercDeck = CardModel.buildRecommendedDeck(
        mercPool,
        preferredAttributes: wind.recommendedWeaknessAttributes,
      );
      expect(windMercDeck.length, 10);
      expect(
        windMercDeck.fold<int>(0, (s, c) => s + c.deckCost),
        lessThanOrEqualTo(CardModel.maxDeckCost),
      );
      // 리더(0번)와 대다수 카드가 불 속성으로 편성되어야 함
      expect(windMercDeck.first.attribute, CardAttribute.fire);
      final fireCount =
          windMercDeck.where((c) => c.attribute == CardAttribute.fire).length;
      expect(fireCount, greaterThanOrEqualTo(7));

      // 2. 키메라 드래곤(본체 물->바람 1순위, 무기 불->물 2순위) 추천 덱
      final chimeraMercDeck = CardModel.buildRecommendedDeck(
        mercPool,
        preferredAttributes: chimera.recommendedWeaknessAttributes,
      );
      expect(chimeraMercDeck.length, 10);
      expect(chimeraMercDeck.first.attribute, CardAttribute.wind);
    });
  });

  group('4. GameSaveService & SoundService 검증', () {
    test('SharedPreferences 기반 덱 저장 · 보호 카드 · 보스 클리어 최고 기록 복원 검증', () async {
      SharedPreferences.setMockInitialValues({});
      final save = GameSaveService();
      await save.load(forceReload: true);

      // 1. 4직업 덱 저장 및 재로드 후 복원 일치 검증
      await save.saveAllDecks(testDecks);
      final mercCard0 = testDecks[JobClass.mercenary]![0].id;
      await save.setCardProtected(mercCard0, true);
      await save.recordClear(bossIdKey: BossId.oltrite.name, rank: 'A RANK', turns: 6);
      await save.recordClear(bossIdKey: BossId.oltrite.name, rank: 'S RANK', turns: 4);
      await save.recordClear(bossIdKey: BossId.oltrite.name, rank: 'B RANK', turns: 9);

      save.resetInMemory();
      await save.load(forceReload: true);

      for (final job in JobClass.values) {
        final restored = save.getSavedDeck(job);
        expect(restored, isNotNull);
        expect(
          restored!.map((c) => c.id).toList(),
          equals(testDecks[job]!.map((c) => c.id).toList()),
        );
      }

      expect(save.protectedCardIds.contains(mercCard0), isTrue);

      final rec = save.getBossRecord(BossId.oltrite.name);
      expect(rec, isNotNull);
      expect(rec!.bestRank, 'S RANK');
      expect(rec.bestTurns, 4);
      expect(rec.clearCount, 3);
    });

    test('SoundService 테스트 환경 재생 로그 및 음소거 토글 검증', () async {
      SharedPreferences.setMockInitialValues({});
      await GameSaveService().load(forceReload: true);
      final sound = SoundService();
      sound.syncFromSave();
      sound.clearTestLog();

      await sound.startBattleBgm();
      expect(sound.isBgmPlaying, isTrue);

      await sound.playSfx(SfxType.click);
      await sound.playSfx(SfxType.enrageAlarm);
      expect(sound.playedSfxLog, containsAllInOrder([SfxType.click, SfxType.enrageAlarm]));

      // 전체 음소거 전환 -> BGM 정지 & 이후 SFX 로그 미기록
      await sound.toggleAllSound();
      expect(sound.sfxEnabled, isFalse);
      expect(sound.bgmEnabled, isFalse);
      expect(sound.isBgmPlaying, isFalse);

      sound.clearTestLog();
      await sound.playSfx(SfxType.attack);
      expect(sound.playedSfxLog, isEmpty);
    });
  });

  group('5. 신규 보스 선택 및 BattleScreen 통합 위젯 검증', () {
    testWidgets('BossSelectionScreen에서 키메라 드래곤 선택 전환 및 RaidDeckScreen 진입 검증',
        (tester) async {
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

      // 기본 선택은 동화형 올트리트
      expect(find.text('동화형 올트리트'), findsOneWidget);

      // 키메라 드래곤 카드 선택
      await tester.tap(find.text('초특급 · 키메라 드래곤'));
      await tester.pumpAndSettle();

      expect(find.text('키메라 드래곤'), findsOneWidget);
      expect(find.text('화염 턱 [무기] (불)'), findsOneWidget);
      expect(find.text('폭풍 날개 [방패] (바람)'), findsOneWidget);
      expect(find.text('본체 [키메라 드래곤] (물)'), findsOneWidget);

      // 선택된 카드의 '덱 편성 후 출격' 탭 -> RaidDeckScreen(bossId: chimeraDragon) 이동
      await tester.tap(find.text('덱 편성 후 출격'));
      await tester.pumpAndSettle();

      final deckScreenFinder = find.byType(RaidDeckScreen);
      expect(deckScreenFinder, findsOneWidget);
      final deckWidget = tester.widget<RaidDeckScreen>(deckScreenFinder);
      expect(deckWidget.bossId, BossId.chimeraDragon);
    });

    testWidgets('BattleScreen 키메라 드래곤 렌더링 및 사운드 토글 버튼 동작 검증',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: BattleScreen(
            equippedDecks: testDecks,
            bossId: BossId.chimeraDragon,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('키메라 드래곤'), findsOneWidget);
      expect(find.text('화염 턱 [무기]'), findsOneWidget);
      expect(find.text('폭풍 날개 [방패]'), findsOneWidget);
      expect(SoundService().isBgmPlaying, isTrue);

      // 사운드 설정 버튼 탭 -> 세부 설정 다이얼로그에서 SFX/BGM 개별 음소거 전환
      final toggleBtn = find.byKey(const Key('sound_toggle_button'));
      expect(toggleBtn, findsOneWidget);
      await tester.tap(toggleBtn);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('sfx_enable_switch')));
      await tester.tap(find.byKey(const Key('bgm_enable_switch')));
      await tester.pumpAndSettle();

      expect(SoundService().sfxEnabled, isFalse);
      expect(SoundService().isBgmPlaying, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('BossSelectionScreen에서 1등급 윈드 드래곤 선택 전환 및 BattleScreen 렌더링 검증',
        (tester) async {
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

      // 윈드 드래곤 카드 선택 -> 단일보스 정보만 표시되고 양옆 파츠는 숨겨져야 함
      await tester.tap(find.text('초특급 · 1등급 윈드 드래곤'));
      await tester.pumpAndSettle();

      expect(find.text('1등급 윈드 드래곤'), findsOneWidget);
      expect(find.text('본체 [윈드 드래곤] (바람)'), findsOneWidget);
      expect(find.textContaining('양옆 파츠 없는 단일 보스'), findsOneWidget);
      expect(find.text('왼팔 [발톱] (바람)'), findsNothing);
      expect(find.text('등 [날개] (바람)'), findsNothing);

      // 덱 편성 후 출격 탭 -> RaidDeckScreen(bossId: windDragon) + 약점 추천 UI 확인
      await tester.tap(find.text('덱 편성 후 출격'));
      await tester.pumpAndSettle();

      final deckWidget = tester.widget<RaidDeckScreen>(find.byType(RaidDeckScreen));
      expect(deckWidget.bossId, BossId.windDragon);
      expect(find.text('약점 추천: 불'), findsOneWidget);
      expect(find.text('4인 약점 일괄 추천'), findsOneWidget);
    });

    testWidgets('BattleScreen 1등급 윈드 드래곤 단일보스 렌더링(양옆 파츠 미표시) 검증',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: BattleScreen(
            equippedDecks: testDecks,
            bossId: BossId.windDragon,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1등급 윈드 드래곤'), findsOneWidget);
      expect(find.text('본체 [윈드 드래곤]'), findsOneWidget);
      expect(find.byKey(const Key('boss_hp_bar_body')), findsOneWidget);
      expect(find.byKey(const Key('boss_hp_bar_weapon')), findsNothing);
      expect(find.byKey(const Key('boss_hp_bar_shield')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    test('가희형 춘향(지옥급) 3부위 스펙 · 3턴 주기 대폭격 · 방어관통 70% 기믹 검증', () {
      final chunhyang = BossModel.createChunhyang();
      expect(chunhyang.id, BossId.chunhyang);
      expect(chunhyang.name, '가희형 춘향');
      expect(chunhyang.difficultyLabel, '지옥급');
      expect(chunhyang.artAssetPath, ArtAssets.bossChunhyang);
      expect(chunhyang.body.attribute, CardAttribute.water);
      expect(chunhyang.body.maxHp, 220000);
      expect(chunhyang.weapon.maxHp, 85000);
      expect(chunhyang.shield.maxHp, 70000);
      expect(chunhyang.recommendedWeaknessAttributes, [CardAttribute.wind]);

      // 3턴 주기 대폭격 패턴 확인
      final t3 = chunhyang.getPatternForTurn(3);
      expect(t3.name, contains('빙결 선녀무'));
      expect(t3.isAoe, isTrue);

      // 방어관통(70%) 기믹 검증: 부호 방어 카드 사용 시 방어력 30%만 적용 로그 출력
      final wealthyDefPool = CardModel.getCardPoolByJob(JobClass.wealthy)
          .where((c) => c.cost <= 3 && c.isDefenseCard)
          .toList();
      final decks = <JobClass, List<CardModel>>{
        for (final job in JobClass.values)
          job: job == JobClass.wealthy
              ? List.generate(10, (i) => wealthyDefPool[i % wealthyDefPool.length])
              : CardModel.getCardPoolByJob(job).take(10).toList(),
      };
      final engine = CombatEngine(decks: decks, boss: chunhyang);
      final defCard = engine.party[JobClass.wealthy]!.hand
          .firstWhere((c) => c.cost <= 3 && c.isDefenseCard);
      expect(engine.selectCard(JobClass.wealthy, defCard), isTrue);
      final report = engine.resolveTurn();
      expect(
        report.logs.any((l) => l.contains('방어 관통!')),
        isTrue,
      );
    });

    testWidgets('BossSelectionScreen 가희형 춘향 선택 및 BattleScreen 3부위 렌더링 검증',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(home: BossSelectionScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('지옥급 · 가희형 춘향'), findsOneWidget);
      await tester.tap(find.text('지옥급 · 가희형 춘향'));
      await tester.pumpAndSettle();
      expect(find.textContaining('방어관통(70%) 보스'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: BattleScreen(
            equippedDecks: testDecks,
            bossId: BossId.chunhyang,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('가희형 춘향'), findsOneWidget);
      expect(find.text('본체 [가희형 춘향]'), findsOneWidget);
      expect(find.byKey(const Key('boss_hp_bar_body')), findsOneWidget);
      expect(find.byKey(const Key('boss_hp_bar_weapon')), findsOneWidget);
      expect(find.byKey(const Key('boss_hp_bar_shield')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
