import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:test_test/engine/combat_engine.dart';
import 'package:test_test/models/art_assets.dart';
import 'package:test_test/models/boss_model.dart';
import 'package:test_test/models/card_model.dart';
import 'package:test_test/models/card_repository.dart';
import 'package:test_test/models/card_skill_spec.dart';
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
        fullTitle: '스킬(각성) 폭열참  적 전체 / 물리 / 8,000의 화속성 대미지  자신 / 3턴 / 물리 대미지 상승, 크리티컬 확률 상승 [3체인 이상] 위력 상승 카드 설명 테스트',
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
      final aoeAction = report.actions.firstWhere(
        (a) => a.card.id == aoeCard.id,
      );

      expect(aoeAction.isAoe, isTrue);
      expect(engine.boss.body.currentHp, lessThan(beforeBody));
      expect(engine.boss.weapon.currentHp, lessThan(beforeWeapon));
      expect(engine.boss.shield.currentHp, lessThan(beforeShield));
    });

    test('지속 버프 및 디버프 부여 후 턴 경과에 따른 잔여 턴 차감 및 만료 검증', () {
      final dummyBoss = BossModel(
        name: '버프 만료 테스트 보스',
        baseAttack: 100,
        body: BossPartModel(
          type: BossPartType.body,
          name: '본체',
          attribute: CardAttribute.fire,
          maxHp: 500000,
        ),
        weapon: BossPartModel(
          type: BossPartType.weapon,
          name: '무기',
          attribute: CardAttribute.wind,
          maxHp: 500000,
        ),
        shield: BossPartModel(
          type: BossPartType.shield,
          name: '방패',
          attribute: CardAttribute.fire,
          maxHp: 500000,
        ),
      );
      final engine = CombatEngine(
        decks: testDecks,
        boss: dummyBoss,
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
        fullTitle: '스킬(각성) 격려참  적 개체 / 물리 / 5,000의 빙속성 대미지  2턴 / 물리 대미지 상승, 크리티컬 확률 상승, 방어력 하락',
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
      expect(chimera.baseAttack, 105000);
      expect(chimera.defenseReduction, closeTo(0.30, 0.001));

      expect(chimera.body.name, '본체 [키메라 드래곤]');
      expect(chimera.body.attribute, CardAttribute.light);
      expect(chimera.body.maxHp, 280000);

      expect(chimera.weapon.name, '화염 턱 [무기]');
      expect(chimera.weapon.attribute, CardAttribute.dark);
      expect(chimera.weapon.maxHp, 130000);

      expect(chimera.shield.name, '폭풍 날개 [방패]');
      expect(chimera.shield.attribute, CardAttribute.dark);
      expect(chimera.shield.maxHp, 105000);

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
      expect(chimera.calculateTurnAttack(), 52500);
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
      expect(wind.baseAttack, 130000);
      expect(wind.defenseReduction, 0.0);
      expect(wind.isWeaponDestroyed, isFalse);
      expect(wind.isShieldDestroyed, isTrue);
      expect(wind.recommendedWeaknessAttributes, [CardAttribute.fire]);

      expect(wind.body.name, '본체 [윈드 드래곤]');
      expect(wind.body.attribute, CardAttribute.wind);
      expect(wind.body.maxHp, 480000);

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

      // 카드 환경 밸런스 검증: 질풍 공명 1중첩 시 3턴 브레스 = 171,600
      wind.increaseSelfBuffStack();
      expect(
        (wind.calculateTurnAttack() * p3.patternMultiplier).round(),
        171600,
      );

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
      final fireCount = windMercDeck
          .where((c) => c.attribute == CardAttribute.fire)
          .length;
      expect(fireCount, greaterThanOrEqualTo(7));

      // 2. 키메라 드래곤(본체 빛->어둠 1순위, 좌우 파츠 어둠->빛 2순위) 추천 덱
      expect(chimera.recommendedWeaknessAttributes, [
        CardAttribute.dark,
        CardAttribute.light,
      ]);
      final chimeraMercDeck = CardModel.buildRecommendedDeck(
        mercPool,
        preferredAttributes: chimera.recommendedWeaknessAttributes,
      );
      expect(chimeraMercDeck.length, 10);
      expect(chimeraMercDeck.first.attribute, CardAttribute.dark);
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
      await save.recordClear(
        bossIdKey: BossId.oltrite.name,
        rank: 'A RANK',
        turns: 6,
      );
      await save.recordClear(
        bossIdKey: BossId.oltrite.name,
        rank: 'S RANK',
        turns: 4,
      );
      await save.recordClear(
        bossIdKey: BossId.oltrite.name,
        rank: 'B RANK',
        turns: 9,
      );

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
      expect(
        sound.playedSfxLog,
        containsAllInOrder([SfxType.click, SfxType.enrageAlarm]),
      );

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
    testWidgets('BossSelectionScreen에서 키메라 드래곤 선택 전환 및 RaidDeckScreen 진입 검증', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const MaterialApp(home: BossSelectionScreen()));
      await tester.pumpAndSettle();

      // 기본 선택은 동화형 올트리트
      expect(find.text('동화형 올트리트'), findsOneWidget);

      // 키메라 드래곤 카드 선택
      await tester.tap(find.text('초특급 · 키메라 드래곤'));
      await tester.pumpAndSettle();

      expect(find.text('키메라 드래곤'), findsOneWidget);
      expect(find.text('화염 턱 [무기] (어둠)'), findsOneWidget);
      expect(find.text('폭풍 날개 [방패] (어둠)'), findsOneWidget);
      expect(find.text('본체 [키메라 드래곤] (빛)'), findsOneWidget);

      // 선택된 카드의 '덱 편성 후 출격' 탭 -> RaidDeckScreen(bossId: chimeraDragon) 이동
      await tester.tap(find.text('덱 편성 후 출격'));
      await tester.pumpAndSettle();

      final deckScreenFinder = find.byType(RaidDeckScreen);
      expect(deckScreenFinder, findsOneWidget);
      final deckWidget = tester.widget<RaidDeckScreen>(deckScreenFinder);
      expect(deckWidget.bossId, BossId.chimeraDragon);
    });

    testWidgets('BattleScreen 키메라 드래곤 렌더링 및 사운드 토글 버튼 동작 검증', (tester) async {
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

    testWidgets(
      'BossSelectionScreen에서 1등급 윈드 드래곤 선택 전환 및 BattleScreen 렌더링 검증',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(const MaterialApp(home: BossSelectionScreen()));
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

        final deckWidget = tester.widget<RaidDeckScreen>(
          find.byType(RaidDeckScreen),
        );
        expect(deckWidget.bossId, BossId.windDragon);
        expect(find.text('약점 추천: 불'), findsOneWidget);
        expect(find.text('4인 약점 일괄 추천'), findsOneWidget);
      },
    );

    testWidgets('BattleScreen 1등급 윈드 드래곤 단일보스 렌더링(양옆 파츠 미표시) 검증', (
      tester,
    ) async {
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
      expect(chunhyang.body.maxHp, 380000);
      expect(chunhyang.weapon.maxHp, 155000);
      expect(chunhyang.shield.maxHp, 125000);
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
              ? List.generate(
                  10,
                  (i) => wealthyDefPool[i % wealthyDefPool.length],
                )
              : CardModel.getCardPoolByJob(job).take(10).toList(),
      };
      final engine = CombatEngine(decks: decks, boss: chunhyang);
      final defCard = engine.party[JobClass.wealthy]!.hand.firstWhere(
        (c) => c.cost <= 3 && c.isDefenseCard,
      );
      expect(engine.selectCard(JobClass.wealthy, defCard), isTrue);
      final report = engine.resolveTurn();
      expect(report.logs.any((l) => l.contains('방어 관통!')), isTrue);
      expect(report.gimmickBannerTitle, 'DEFENSE PIERCE 70%');
      expect(report.gimmickBannerSubtitle, contains('70%'));
    });

    test('가희형 춘향 거센 공세 동요 기믹(부호 공격력 +60% 최대 2회 · 배너 피드백) 검증', () {
      final chunhyang = BossModel.createChunhyang();
      const windMercCard = CardModel(
        id: 'test_merc_wind_burst',
        name: '테스트 풍속성 강타',
        cost: 2,
        attribute: CardAttribute.wind,
        job: JobClass.mercenary,
        value: 45000,
      );
      final decks = <JobClass, List<CardModel>>{
        for (final job in JobClass.values)
          job: job == JobClass.mercenary
              ? List.generate(10, (_) => windMercCard)
              : CardModel.getCardPoolByJob(job).take(10).toList(),
      };
      final engine = CombatEngine(decks: decks, boss: chunhyang);

      // 1회차 동요 발동: 용병 풍속성 강타로 35,000 이상 피해 달성
      final burstCard = engine.party[JobClass.mercenary]!.hand.first;
      expect(
        engine.selectCard(
          JobClass.mercenary,
          burstCard,
          targetPart: BossPartType.weapon,
        ),
        isTrue,
      );
      final report1 = engine.resolveTurn();

      expect(
        report1.totalDamageDealt,
        greaterThanOrEqualTo(CombatEngine.chunhyangResonanceDamageThreshold),
      );
      expect(engine.chunhyangResonanceCount, 1);
      expect(engine.attackBonusRateFor(JobClass.wealthy), closeTo(0.60, 0.001));
      expect(
        engine.attackBonusRateFor(JobClass.mercenary),
        closeTo(0.0, 0.001),
      );
      expect(report1.gimmickBannerTitle, 'CHUNHYANG RESONANCE (1/2)');
      expect(report1.logs.any((l) => l.contains('춘향의 동요! (1/2)')), isTrue);

      // 2회차 동요 발동: 최대 2회 중첩 시 부호 공격력 +120%
      final burstCard2 = engine.party[JobClass.mercenary]!.hand.first;
      expect(
        engine.selectCard(
          JobClass.mercenary,
          burstCard2,
          targetPart: BossPartType.weapon,
        ),
        isTrue,
      );
      final report2 = engine.resolveTurn();
      expect(engine.chunhyangResonanceCount, 2);
      expect(engine.attackBonusRateFor(JobClass.wealthy), closeTo(1.20, 0.001));
      expect(report2.gimmickBannerTitle, 'CHUNHYANG RESONANCE (2/2)');
    });

    testWidgets('BossSelectionScreen 가희형 춘향 선택 및 BattleScreen 3부위 렌더링 검증', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const MaterialApp(home: BossSelectionScreen()));
      await tester.pumpAndSettle();

      expect(find.text('지옥급 · 가희형 춘향'), findsOneWidget);
      await tester.tap(find.text('지옥급 · 가희형 춘향'));
      await tester.pumpAndSettle();
      expect(find.textContaining('TIP: 한빙의 가락은 방패 너머로 스며듭니다.'), findsOneWidget);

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

    testWidgets('보스 선택 -> 덱 편성 진입 후 좌측 상단 뒤로가기 클릭 시 보스 선택 화면으로 복귀 검증',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(home: BossSelectionScreen()),
      );
      await tester.pumpAndSettle();

      // 올트리트 선택 상태에서 '덱 편성 후 출격' 탭 -> RaidDeckScreen 진입
      await tester.tap(find.text('덱 편성 후 출격'));
      await tester.pumpAndSettle();
      expect(find.byType(RaidDeckScreen), findsOneWidget);

      // 좌측 상단 뒤로가기(arrow_back) 탭 -> 직전 BossSelectionScreen으로 복귀
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.byType(BossSelectionScreen), findsOneWidget);
      expect(find.byType(RaidDeckScreen), findsNothing);
    });

    test('SoundService BGM 볼륨 조절 시 재생 상태가 끊기지 않고 실시간 볼륨만 반영됨', () async {
      SharedPreferences.setMockInitialValues({});
      await GameSaveService().load();
      final sound = SoundService();
      sound.clearTestLog();
      sound.bgmEnabled = true;
      await sound.startBattleBgm();
      expect(sound.isBgmPlaying, isTrue);

      sound.setBgmVolumeLive(0.35);
      expect(sound.bgmVolume, closeTo(0.35, 0.001));
      expect(sound.isBgmPlaying, isTrue);

      await sound.setBgmVolume(0.0);
      expect(sound.bgmVolume, 0.0);
      expect(sound.isBgmPlaying, isTrue);

      await sound.setBgmVolume(0.65);
      expect(sound.bgmVolume, closeTo(0.65, 0.001));
      expect(sound.isBgmPlaying, isTrue);
    });

    test('5속성(광·암) 파싱 및 상호 2.0x 약점 상성 검증', () {
      final lightCard = CardModel.fromJson({
        'id': 'test_light_1',
        'name': '빛의 기사',
        'cost': 2,
        'attribute': '광',
        'value': 10000,
        'job': 'mercenary',
      });
      final darkCard = CardModel.fromJson({
        'id': 'test_dark_1',
        'name': '어둠의 마녀',
        'cost': 2,
        'attribute': '암',
        'value': 10000,
        'job': 'thief',
      });

      expect(lightCard.attribute, CardAttribute.light);
      expect(darkCard.attribute, CardAttribute.dark);
      expect(
        CombatEngine.getAttributeMultiplier(
          CardAttribute.light,
          CardAttribute.dark,
        ),
        2.0,
      );
      expect(
        CombatEngine.getAttributeMultiplier(
          CardAttribute.dark,
          CardAttribute.light,
        ),
        2.0,
      );
      expect(BossModel.weaknessOf(CardAttribute.light), CardAttribute.dark);
      expect(BossModel.weaknessOf(CardAttribute.dark), CardAttribute.light);
    });

    test('물리/마법 방어 및 디버프 채널 분리 적용 검증', () {
      const physDefCard = CardModel(
        id: 'test_phys_def',
        name: '물리 철벽',
        cost: 2,
        attribute: CardAttribute.fire,
        job: JobClass.wealthy,
        value: 20000,
        effect: '아군 전원/2턴 물리 방어 20000 상승',
      );
      const magicDefCard = CardModel(
        id: 'test_magic_def',
        name: '마법 결계',
        cost: 2,
        attribute: CardAttribute.water,
        job: JobClass.wealthy,
        value: 20000,
        effect: '아군 전원/2턴 마법 방어 20000 상승',
      );

      expect(physDefCard.skillSpec.defenseChannel, SkillDamageChannel.physical);
      expect(magicDefCard.skillSpec.defenseChannel, SkillDamageChannel.magic);

      // 올트리트 1턴은 물리 공격(85,000) -> 물방은 20,000(100%), 마방은 7,000(35%) 적용
      final physEngine = CombatEngine(
        decks: {
          for (final job in JobClass.values)
            job: job == JobClass.wealthy
                ? List.generate(10, (_) => physDefCard)
                : testDecks[job]!,
        },
        boss: BossModel.createOltrite(),
        random: Random(1),
      );
      physEngine.selectCard(
        JobClass.wealthy,
        physEngine.party[JobClass.wealthy]!.hand.first,
      );
      final physReport = physEngine.resolveTurn();
      expect(physReport.partyDefenseBuff, 20000);

      final magEngine = CombatEngine(
        decks: {
          for (final job in JobClass.values)
            job: job == JobClass.wealthy
                ? List.generate(10, (_) => magicDefCard)
                : testDecks[job]!,
        },
        boss: BossModel.createOltrite(),
        random: Random(1),
      );
      magEngine.selectCard(
        JobClass.wealthy,
        magEngine.party[JobClass.wealthy]!.hand.first,
      );
      final magReport = magEngine.resolveTurn();
      expect(magReport.partyDefenseBuff, 7000);
    });

    test('직업별 추천 덱 자동 편성: 고레어도(UR/MR) 직업 특성 우선 + 빌드업 2장 혼합 검증', () {
      final chunhyang = BossModel.createChunhyang();

      for (final job in JobClass.values) {
        final pool = CardModel.getCardPoolByJob(job);
        final deck = CardModel.buildRecommendedDeck(
          pool,
          preferredAttributes: chunhyang.recommendedWeaknessAttributes,
          targetJob: job,
        );

        expect(deck.length, 10, reason: '${job.label} 덱은 10장이어야 함');
        expect(
          deck.fold<int>(0, (s, c) => s + c.deckCost),
          lessThanOrEqualTo(CardModel.maxDeckCost),
          reason: '${job.label} 덱은 50 CP 이하',
        );

        // 후반 한방 빌드업(버프/디버프/드로우) 카드 2장 이상 포함
        final buildupCount =
            deck.where((c) => CardModel.isBuildupCard(c, job)).length;
        expect(
          buildupCount,
          greaterThanOrEqualTo(2),
          reason: '${job.label} 덱에 빌드업 카드가 최소 2장 이상 포함되어야 함',
        );

        // 고레어도(MR/UR) 카드는 직업 특성에 어울리는 카드 위주로 선별
        final highRarityCards =
            deck.where((c) => c.rarity == 'MR' || c.rarity == 'UR').toList();
        expect(highRarityCards, isNotEmpty);
        final signatureHighRarityCount = highRarityCards
            .where((c) => CardModel.isJobSignatureCard(c, job))
            .length;
        expect(
          signatureHighRarityCount,
          greaterThanOrEqualTo((highRarityCards.length / 2).ceil()),
          reason: '${job.label} 고레어도(MR/UR) 카드의 과반이 직업 특성 카드여야 함',
        );
      }
    });

    testWidgets('RaidDeckScreen 추천 덱 방식 선택(빌드업 vs 화력 기존) 전환 및 적용 검증',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: RaidDeckScreen(
            initialDecks: testDecks,
            bossId: BossId.chunhyang,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('recommended_strategy_toggle')),
        findsOneWidget,
      );
      expect(find.text('빌드업'), findsOneWidget);
      expect(find.text('화력(기존)'), findsOneWidget);

      // 기존 방식(약점·화력) 선택 후 추천 덱 탭 -> 스낵바에 기존 방식 표시
      await tester.tap(find.byKey(const Key('strategy_btn_weaknessPower')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('추천 덱'));
      await tester.pumpAndSettle();
      expect(find.textContaining('약점·화력(기존)'), findsOneWidget);

      // 빌드업 방식 선택 후 4인 약점 일괄 추천 탭 -> 스낵바에 빌드업 방식 표시
      await tester.tap(find.byKey(const Key('strategy_btn_balancedBuildup')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('4인 약점 일괄 추천'));
      await tester.pumpAndSettle();
      expect(find.textContaining('직업·빌드업'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('실전 전투 튜토리얼: 중앙 적 정보·지정 카드 필수 선택 · 1~3턴 수동 가이드 · 4턴 자유 전환 검증',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final tutorialDecks = CardModel.buildTutorialDecks();
      for (final job in JobClass.values) {
        expect(tutorialDecks[job]!.length, 10);
      }

      await tester.pumpWidget(
        MaterialApp(
          home: BattleScreen(
            equippedDecks: tutorialDecks,
            bossId: BossId.windDragon,
            customBoss: BossModel.createTutorialDragon(),
            isTutorialMode: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1턴 1단계: 원작 스카아하 포트레이트 + 대화창 표시 -> 다음 클릭 -> 적 기본 정보 + 지정 카드 표시
      expect(find.byKey(const Key('tutorial_center_overlay')), findsOneWidget);
      expect(
        find.byKey(const Key('tutorial_navigator_portrait')),
        findsOneWidget,
      );
      expect(find.text('스승 · 스카아하'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tutorial_dialogue_next_btn')));
      await tester.pumpAndSettle();
      expect(find.textContaining('적 기본 정보'), findsOneWidget);
      expect(find.textContaining('훈련용 드래곤 (튜토리얼)'), findsWidgets);
      expect(find.textContaining('필수 지정 카드 (용병)'), findsOneWidget);

      // 중앙 안내 닫기
      await tester.tap(find.byKey(const Key('tutorial_overlay_confirm_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tutorial_center_overlay')), findsNothing);

      // 1~4턴: AI 모드 강제 활성화(잠금) + 1턴 가이드 배너 표시
      expect(find.text('AI 튜토리얼 (1~4T)'), findsOneWidget);
      final aiSwitch1 = tester.widget<Switch>(
        find.byKey(const Key('battle_ai_mode_switch')),
      );
      expect(aiSwitch1.value, isTrue);
      expect(aiSwitch1.onChanged, isNull);
      expect(
        find.byKey(const Key('tutorial_battle_guide_banner')),
        findsOneWidget,
      );

      // 지정 카드를 선택하지 않고 [턴 종료] 클릭 시 턴 진행 차단 검증
      await tester.tap(find.text('전투개시'));
      await tester.pumpAndSettle();
      expect(find.textContaining('튜토리얼 미션:'), findsOneWidget);
      expect(find.text('TURN 1'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 3));

      // 1턴(용병): 지정 카드 먼저 클릭 -> 드래곤 본체 클릭 -> 턴 종료
      await tester.tap(find.byKey(const Key('tutorial_required_card_badge')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('boss_hp_bar_body')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('전투개시'));
      await tester.pumpAndSettle(const Duration(seconds: 2));

      // 2턴(부호): 우아사하 대화 -> 다음 -> 부호 지정 방어 카드 -> 아군 클릭 -> 턴 종료
      expect(find.byKey(const Key('tutorial_center_overlay')), findsOneWidget);
      await tester.tap(find.byKey(const Key('tutorial_dialogue_next_btn')));
      await tester.pumpAndSettle();
      expect(find.textContaining('필수 지정 카드 (부호)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tutorial_overlay_confirm_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tutorial_required_card_badge')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ally_slot_mercenary')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('전투개시'));
      await tester.pumpAndSettle(const Duration(seconds: 2));

      // 3턴(도적): 우아사하 대화 -> 다음 -> 도적 지정 디버프 카드 -> 드래곤 클릭 -> 턴 종료
      expect(find.byKey(const Key('tutorial_center_overlay')), findsOneWidget);
      await tester.tap(find.byKey(const Key('tutorial_dialogue_next_btn')));
      await tester.pumpAndSettle();
      expect(find.textContaining('필수 지정 카드 (도적)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tutorial_overlay_confirm_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tutorial_required_card_badge')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('boss_hp_bar_body')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('전투개시'));
      await tester.pumpAndSettle(const Duration(seconds: 2));

      // 4턴(가희): 우아사하 대화 -> 다음 -> 가희 지정 힐 카드 -> 아군 클릭 -> 턴 종료
      expect(find.byKey(const Key('tutorial_center_overlay')), findsOneWidget);
      await tester.tap(find.byKey(const Key('tutorial_dialogue_next_btn')));
      await tester.pumpAndSettle();
      expect(find.textContaining('필수 지정 카드 (가희)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tutorial_overlay_confirm_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tutorial_required_card_badge')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ally_slot_mercenary')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('전투개시'));
      await tester.pumpAndSettle(const Duration(seconds: 2));

      // 5턴 진입: 자유 전투 전환 및 AI 스위치 잠금 해제
      expect(find.text('TUTORIAL COMPLETE · 자유 전투'), findsOneWidget);
      final aiSwitch5 = tester.widget<Switch>(
        find.byKey(const Key('battle_ai_mode_switch')),
      );
      expect(aiSwitch5.onChanged, isNotNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('아군 전체(좌측 ALL) · 아군 단일(개별 지정) · 적 전체(중앙 ALL) 타겟팅 UI 검증',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const allHealCard = CardModel(
        id: 'test_all_heal',
        name: '테스트 전체 치유',
        cost: 2,
        attribute: CardAttribute.water,
        job: JobClass.bard,
        value: 8000,
        effect: '아군 전원/HP 8000 회복',
      );
      const aoeAtkCard = CardModel(
        id: 'test_aoe_atk',
        name: '테스트 광역 일격',
        cost: 2,
        attribute: CardAttribute.fire,
        job: JobClass.mercenary,
        value: 12000,
        effect: '적 전체/물리/12000의 화속성 대미지',
      );

      expect(allHealCard.isAllAllyTargetCard, isTrue);
      expect(aoeAtkCard.isAllEnemyTargetCard, isTrue);

      final customDecks = <JobClass, List<CardModel>>{
        for (final job in JobClass.values)
          job: job == JobClass.bard
              ? List.generate(
                  10,
                  (i) => allHealCard.copyWith(id: 'test_all_heal_$i'),
                )
              : (job == JobClass.mercenary
                  ? List.generate(
                      10,
                      (i) => aoeAtkCard.copyWith(id: 'test_aoe_atk_$i'),
                    )
                  : testDecks[job]!),
      };

      // 1) 가희 전체 힐 선택 -> 좌측 ALL 버튼 표시 -> 클릭 시 READY 확정
      await tester.pumpWidget(
        MaterialApp(
          home: BattleScreen(
            equippedDecks: customDecks,
            initialPlayerJob: JobClass.bard,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('테스트 전체 치유').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ally_all_target_btn')), findsOneWidget);
      await tester.tap(find.byKey(const Key('ally_all_target_btn')));
      await tester.pumpAndSettle();
      expect(find.text('READY'), findsOneWidget);

      // 2) 용병 적 전체(AOE) 공격 선택 -> 중앙 황금 ALL 레티클 표시 -> 클릭 시 READY 확정
      await tester.pumpWidget(
        MaterialApp(
          home: BattleScreen(
            key: const ValueKey('aoe_battle_screen'),
            equippedDecks: customDecks,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('테스트 광역 일격').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('enemy_all_target_btn')), findsOneWidget);
      await tester.tap(find.byKey(const Key('enemy_all_target_btn')));
      await tester.pumpAndSettle();
      expect(find.text('READY'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('드로우 보너스 누락 카드(드로+1 / 전각 드로+１) 자동 복원 및 실제 드로우 로그 검증', () {
      final allCards = CardRepository().allCards;
      final mordred =
          allCards.firstWhere((c) => c.id == 'wealthy_gm_mr_556');
      final karudis =
          allCards.firstWhere((c) => c.id == 'bard_gm_sr_42');
      expect(mordred.drawBonus, 1);
      expect(karudis.drawBonus, 1);

      const drawCard = CardModel(
        id: 'test_draw_1',
        name: '테스트 드로우',
        cost: 1,
        attribute: CardAttribute.water,
        job: JobClass.wealthy,
        value: 5000,
        drawBonus: 1,
      );
      const cheapCard = CardModel(
        id: 'test_cheap_1',
        name: '테스트 저코',
        cost: 1,
        attribute: CardAttribute.water,
        job: JobClass.wealthy,
        value: 4000,
      );
      final decks = <JobClass, List<CardModel>>{
        for (final job in JobClass.values)
          job: job == JobClass.wealthy
              ? [
                  drawCard,
                  ...List.generate(
                    9,
                    (i) => cheapCard.copyWith(id: 'test_cheap_$i'),
                  ),
                ]
              : testDecks[job]!,
      };
      final engine = CombatEngine(
        decks: decks,
        boss: BossModel.createTutorialDragon(),
        random: Random(1),
      );
      final wealthy = engine.party[JobClass.wealthy]!;
      // 손패에 drawCard가 없다면 0번에 배치, 이미 있다면 그대로 사용
      if (!wealthy.hand.any((c) => c.id == drawCard.id)) {
        wealthy.hand[0] = drawCard;
      }
      final drawInHand =
          wealthy.hand.firstWhere((c) => c.id == drawCard.id);
      final otherInHand =
          wealthy.hand.firstWhere((c) => c.id != drawCard.id);
      // 2장 사용(손패 5 -> 3장) 후 드로우 +1 적용 -> 다음 턴 2장 드로우로 손패 5장 복원
      expect(engine.selectCard(JobClass.wealthy, drawInHand), isTrue);
      expect(engine.selectCard(JobClass.wealthy, otherInHand), isTrue);
      final report = engine.resolveTurn();

      expect(report.turnDrawBonus, 1);
      expect(wealthy.hand.length, 5);
      expect(
        report.logs.any((l) => l.contains('드로우 보너스 +1')),
        isTrue,
      );
    });

    testWidgets('전투개시 버튼 · 배속 전환(x1/x1.5/x2) · 원작 스타일 대형 스킬 컷인 검증',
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

      // 1) 전투개시 버튼 및 기본 배속(x1.5) 확인
      expect(find.text('전투개시'), findsOneWidget);
      final speedBtn = find.byKey(const Key('battle_speed_button'));
      expect(speedBtn, findsOneWidget);
      expect(find.text('x1.5'), findsOneWidget);

      // 2) 배속 순환: x1.5 -> x2 -> x1 -> x1.5
      await tester.tap(speedBtn);
      await tester.pumpAndSettle();
      expect(find.text('x2'), findsOneWidget);

      await tester.tap(speedBtn);
      await tester.pumpAndSettle();
      expect(find.text('x1'), findsOneWidget);

      await tester.tap(speedBtn);
      await tester.pumpAndSettle();
      expect(find.text('x1.5'), findsOneWidget);

      // 3) 전투개시 클릭 후 카드 시전 중 원작 대형 시네마틱 컷인 표시 검증
      await tester.tap(find.text('전투개시'));
      bool sawCinematicCutIn = false;
      for (int i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 80));
        if (find.byKey(const Key('cinematic_skill_cutin')).evaluate().isNotEmpty) {
          sawCinematicCutIn = true;
          break;
        }
      }
      expect(sawCinematicCutIn, isTrue);

      await tester.pumpAndSettle();
      expect(find.text('TURN 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
