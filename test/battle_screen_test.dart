import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:test_test/models/card_model.dart';
import 'package:test_test/models/card_repository.dart';
import 'package:test_test/screens/battle_screen.dart';
import 'package:test_test/screens/raid_deck_screen.dart';
import 'package:test_test/widgets/combat_vfx_overlay.dart';

void main() {
  late Map<JobClass, List<CardModel>> testDecks;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await CardRepository().load();
  });

  setUp(() {
    testDecks = {};
    for (final job in JobClass.values) {
      testDecks[job] = CardModel.getCardPoolByJob(job).take(10).toList();
    }
  });

  testWidgets('BattleScreen 가로형 UI 정상 렌더링 및 주요 컴포넌트 표시 검증', (tester) async {
    // 가로 모드 해상도 세팅 (1280 x 720)
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 7턴까지 승패가 조기 결정되지 않도록 안정적인 생존 테스트 덱 구성
    final enrageDecks = <JobClass, List<CardModel>>{
      for (final job in JobClass.values)
        job: List.generate(
          10,
          (i) => CardModel(
            id: 'enrage_${job.name}_$i',
            name: '생존 테스트 ${job.label} $i',
            cost: 2,
            attribute: CardAttribute.water,
            job: job,
            value: job == JobClass.bard
                ? 9000
                : (job == JobClass.wealthy ? 8000 : 1000),
          ),
        ),
    };

    await tester.pumpWidget(
      MaterialApp(
        home: BattleScreen(equippedDecks: enrageDecks),
      ),
    );
    await tester.pumpAndSettle();

    // 1. 상단 바 검증
    expect(find.text('TURN 1'), findsOneWidget);
    expect(find.textContaining('광폭화 0스택'), findsOneWidget);
    expect(find.text('AI 자동 모드'), findsOneWidget);

    // 2. 보스 영역 (3개 부위 및 원작 스타일 상성 다이어그램) 검증
    expect(find.text('동화형 올트리트'), findsOneWidget);
    expect(find.byKey(const Key('attribute_affinity_chart')), findsOneWidget);
    expect(find.text('콩나무 [무기]'), findsOneWidget);
    expect(find.text('본체 [올트리트]'), findsOneWidget);
    expect(find.text('하프 [방패]'), findsOneWidget);
    expect(find.textContaining('예고:'), findsOneWidget);
    expect(find.textContaining('약점:'), findsWidgets); // 보스 부위별 약점 배지

    // 3. 파티원 4인 상태 바 검증
    expect(find.text('용병'), findsAtLeastNWidgets(1));
    expect(find.text('부호'), findsAtLeastNWidgets(1));
    expect(find.text('도적'), findsAtLeastNWidgets(1));
    expect(find.text('가희'), findsAtLeastNWidgets(1));

    // 4. 하단 핸드 & 액션 영역 검증
    expect(find.text('용병 AP'), findsOneWidget);
    expect(find.text('AP 3 / 3'), findsOneWidget);
    expect(find.textContaining('다음 드로우 +'), findsOneWidget);
    expect(find.text('전투개시'), findsOneWidget);

    // 5. 손패 카드별 코스트(AP소모량) 및 상성 표기 검증
    expect(find.textContaining(' AP'), findsWidgets); // 카드별 코스트(AP소모량)
    expect(find.textContaining('속성'), findsWidgets); // 속성 명칭 배지
  });

  testWidgets('카드 탭 시 선택/해제 및 AP 변화 검증', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 7턴까지 승패가 조기 결정되지 않도록 안정적인 생존 테스트 덱 구성
    final enrageDecks = <JobClass, List<CardModel>>{
      for (final job in JobClass.values)
        job: List.generate(
          10,
          (i) => CardModel(
            id: 'enrage_${job.name}_$i',
            name: '생존 테스트 ${job.label} $i',
            cost: 2,
            attribute: CardAttribute.water,
            job: job,
            value: job == JobClass.bard
                ? 9000
                : (job == JobClass.wealthy ? 8000 : 1000),
          ),
        ),
    };

    await tester.pumpWidget(
      MaterialApp(
        home: BattleScreen(equippedDecks: enrageDecks),
      ),
    );
    await tester.pumpAndSettle();

    // 1. 보스 정보 확인을 위해 보스(본체)를 먼저 클릭해도 정상 선택/정보 표시됨을 검증
    await tester.tap(find.byKey(const Key('boss_hp_bar_body')));
    await tester.pumpAndSettle();
    expect(find.textContaining('보스 정보:'), findsOneWidget);

    final cards = find.byType(AnimatedContainer);
    expect(cards, findsWidgets);

    // 2. 카드 먼저 선택 -> 보스 체력바 후선택으로 READY 확정 검증
    bool tapped = false;
    for (int i = 0; i < cards.evaluate().length; i++) {
      await tester.tap(cards.at(i));
      await tester.pumpAndSettle();
      if (find.text('대상 클릭!').evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const Key('boss_hp_bar_body')));
        await tester.pumpAndSettle();
        if (find.text('READY').evaluate().isNotEmpty) {
          tapped = true;
          break;
        }
      }
    }

    // 최소 한 장 이상 정상 선택(READY 배지 표시)됨을 검증
    expect(tapped, isTrue);
    expect(find.text('READY'), findsWidgets);
  });

  testWidgets('턴 종료 버튼 클릭 시 정산 다이얼로그 없이 즉시 다음 턴 진행 검증', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 7턴까지 승패가 조기 결정되지 않도록 안정적인 생존 테스트 덱 구성
    final enrageDecks = <JobClass, List<CardModel>>{
      for (final job in JobClass.values)
        job: List.generate(
          10,
          (i) => CardModel(
            id: 'enrage_${job.name}_$i',
            name: '생존 테스트 ${job.label} $i',
            cost: 2,
            attribute: CardAttribute.water,
            job: job,
            value: job == JobClass.bard
                ? 9000
                : (job == JobClass.wealthy ? 8000 : 1000),
          ),
        ),
    };

    await tester.pumpWidget(
      MaterialApp(
        home: BattleScreen(equippedDecks: enrageDecks),
      ),
    );
    await tester.pumpAndSettle();

    // 턴 종료 버튼 탭
    await tester.tap(find.text('전투개시'));
    await tester.pumpAndSettle();

    // 매 턴 정산 다이얼로그 없이 즉시 2턴으로 진행되어야 함
    expect(find.text('제 1 턴 정산 결과'), findsNothing);
    expect(find.text('TURN 2'), findsOneWidget);
  });

  testWidgets('손패 카드 길게 누를 경우 세부 효과 모달 다이얼로그 노출 검증', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 7턴까지 승패가 조기 결정되지 않도록 안정적인 생존 테스트 덱 구성
    final enrageDecks = <JobClass, List<CardModel>>{
      for (final job in JobClass.values)
        job: List.generate(
          10,
          (i) => CardModel(
            id: 'enrage_${job.name}_$i',
            name: '생존 테스트 ${job.label} $i',
            cost: 2,
            attribute: CardAttribute.water,
            job: job,
            value: job == JobClass.bard
                ? 9000
                : (job == JobClass.wealthy ? 8000 : 1000),
          ),
        ),
    };

    await tester.pumpWidget(
      MaterialApp(
        home: BattleScreen(equippedDecks: enrageDecks),
      ),
    );
    await tester.pumpAndSettle();

    // 손패 카드 속성 배지 길게 누름
    final cardSlot = find.textContaining('속성').first;
    await tester.longPress(cardSlot);
    await tester.pumpAndSettle();

    // 카드 세부 효과 다이얼로그가 열렸는지 검증
    expect(find.textContaining('속성 |'), findsOneWidget);
    expect(find.textContaining('현재 타겟:'), findsOneWidget);
    expect(find.textContaining('속성 상성:'), findsOneWidget);
    expect(find.text('닫기'), findsOneWidget);

    // 닫기 클릭 시 정상 종료 검증
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();
    expect(find.text('닫기'), findsNothing);
  });

  testWidgets('보스 체력바 클릭 시 공격 타겟 부위 전환 검증', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 7턴까지 승패가 조기 결정되지 않도록 안정적인 생존 테스트 덱 구성
    final enrageDecks = <JobClass, List<CardModel>>{
      for (final job in JobClass.values)
        job: List.generate(
          10,
          (i) => CardModel(
            id: 'enrage_${job.name}_$i',
            name: '생존 테스트 ${job.label} $i',
            cost: 2,
            attribute: CardAttribute.water,
            job: job,
            value: job == JobClass.bard
                ? 9000
                : (job == JobClass.wealthy ? 8000 : 1000),
          ),
        ),
    };

    await tester.pumpWidget(
      MaterialApp(
        home: BattleScreen(equippedDecks: enrageDecks),
      ),
    );
    await tester.pumpAndSettle();

    // 콩나무 [무기] 체력바 클릭 시 타겟이 콩나무로 변경되고 카드 상세 모달에도 반영되는지 확인
    await tester.tap(find.text('콩나무 [무기]'));
    await tester.pumpAndSettle();
    await tester.longPress(find.textContaining('속성').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('현재 타겟: 콩나무 [무기]'), findsOneWidget);
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();

    // 하프 [방패] 체력바 클릭 시 타겟 전환 검증
    await tester.tap(find.text('하프 [방패]'));
    await tester.pumpAndSettle();
    await tester.longPress(find.textContaining('속성').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('현재 타겟: 하프 [방패]'), findsOneWidget);
  });

  testWidgets('레이드 도중 후퇴 버튼 클릭 시 확인 다이얼로그 및 나가기 동작 검증', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => BattleScreen(equippedDecks: testDecks),
                  ),
                ),
                child: const Text('진입'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('진입'));
    await tester.pumpAndSettle();

    expect(find.text('후퇴'), findsOneWidget);
    await tester.tap(find.text('후퇴'));
    await tester.pumpAndSettle();

    expect(find.text('레이드 후퇴'), findsOneWidget);
    expect(find.text('계속 전투'), findsOneWidget);
    expect(find.text('덱 편성으로'), findsOneWidget);
    expect(find.text('로비로 나가기'), findsOneWidget);

    // 계속 전투 선택 시 전투 유지
    await tester.tap(find.text('계속 전투'));
    await tester.pumpAndSettle();
    expect(find.byType(BattleScreen), findsOneWidget);

    // 다시 후퇴 -> 덱 편성으로 선택 시 이전 화면으로 복귀
    await tester.tap(find.text('후퇴'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('덱 편성으로'));
    await tester.pumpAndSettle();
    expect(find.byType(BattleScreen), findsNothing);
    expect(find.text('진입'), findsOneWidget);
  });

  test('전체 모션 타입 분류(CombatVfxPainter.resolveMotionType) 검증', () {
    const lightPhysMerc = CardModel(
      id: 'lp_m',
      name: '경량 일섬',
      cost: 2,
      attribute: CardAttribute.fire,
      job: JobClass.mercenary,
      value: 5000,
      effect: '화속성 물리 대미지 5000',
    );
    const lightPhysThief = CardModel(
      id: 'lp_t',
      name: '도적 단검 물리',
      cost: 3,
      attribute: CardAttribute.wind,
      job: JobClass.thief,
      value: 5000,
      effect: '풍속성 물리 대미지 5000',
    );
    const heavyPhysMerc = CardModel(
      id: 'hp_m',
      name: '강공 대검',
      cost: 4,
      attribute: CardAttribute.fire,
      job: JobClass.mercenary,
      value: 9000,
      effect: '화속성 물리 대미지 9000',
    );
    const magicLightThief = CardModel(
      id: 'mg_t',
      name: '도적 마법탄',
      cost: 2,
      attribute: CardAttribute.water,
      job: JobClass.thief,
      value: 5000,
      effect: '빙속성 마법 대미지 5000',
    );
    const magicSpThief = CardModel(
      id: 'mg_sp',
      name: '도적 SP 비술',
      cost: 4,
      attribute: CardAttribute.fire,
      job: JobClass.thief,
      value: 9800,
      effect: '화속성 마법 대미지 9800',
      rarity: 'UR',
    );
    const guardWealthy = CardModel(
      id: 'gd_w',
      name: '철벽 방어',
      cost: 2,
      attribute: CardAttribute.water,
      job: JobClass.wealthy,
      value: 2000,
    );
    const debuffCommon = CardModel(
      id: 'db_c',
      name: '약화술',
      cost: 2,
      attribute: CardAttribute.wind,
      job: JobClass.thief,
      value: 3100,
      effect: '전 직업 공용 / 풍속성 지원 및 적 약화 (3100)',
      isCommon: true,
    );
    const healBard = CardModel(
      id: 'hl_b',
      name: '신성 치유',
      cost: 3,
      attribute: CardAttribute.wind,
      job: JobClass.bard,
      value: 6500,
      effect: '아군 전원 / 풍속성 신성 치유 회복 (6500)',
    );
    const healSpBard = CardModel(
      id: 'hl_sp',
      name: '가희 SP 치유',
      cost: 4,
      attribute: CardAttribute.wind,
      job: JobClass.bard,
      value: 9200,
      effect: '아군 전원 / 풍속성 신성 치유 회복 (9200)',
      rarity: 'UR',
    );

    expect(
      CombatVfxPainter.resolveMotionType(lightPhysMerc),
      CombatMotionType.physicalLight,
    );
    expect(
      CombatVfxPainter.resolveMotionType(lightPhysThief),
      CombatMotionType.physicalLight,
    );
    expect(
      CombatVfxPainter.resolveMotionType(heavyPhysMerc),
      CombatMotionType.physicalHeavy,
    );
    expect(
      CombatVfxPainter.resolveMotionType(magicLightThief),
      CombatMotionType.magicLight,
    );
    expect(
      CombatVfxPainter.resolveMotionType(magicSpThief),
      CombatMotionType.magicHeavySp,
    );
    expect(
      CombatVfxPainter.resolveMotionType(guardWealthy),
      CombatMotionType.supportBuff,
    );
    expect(
      CombatVfxPainter.resolveMotionType(debuffCommon),
      CombatMotionType.debuff,
    );
    expect(
      CombatVfxPainter.resolveMotionType(healBard),
      CombatMotionType.heal,
    );
    expect(
      CombatVfxPainter.resolveMotionType(healSpBard),
      CombatMotionType.healSp,
    );
  });

  testWidgets('4직업 선택(예: 도적)으로 레이드 입장 및 전투 중 조작 직업 전환 검증', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: RaidDeckScreen(initialDecks: testDecks),
      ),
    );
    await tester.pumpAndSettle();

    // 도적 덱 탭 선택 -> 출전 표시 및 레이드 시작
    await tester.tap(find.text('도적 덱'));
    await tester.pumpAndSettle();
    expect(find.text('출전: 도적'), findsOneWidget);

    await tester.tap(find.text('레이드 시작'));
    await tester.pumpAndSettle();

    // BattleScreen이 용병이 아닌 도적을 메인 플레이어로 시작해야 함
    expect(find.byType(BattleScreen), findsOneWidget);
    expect(find.text('도적 AP'), findsOneWidget);
    expect(find.text('용병 AP'), findsNothing);

    // 전투 중 좌측 가희 슬롯 탭 시 메인 조작 직업이 가희로 전환
    await tester.tap(find.text('가희').first);
    await tester.pumpAndSettle();
    expect(find.text('가희 AP'), findsOneWidget);
    expect(find.text('도적 AP'), findsNothing);
  });

  testWidgets('전투 중 카드 컷인 배너가 시전 아군의 좌측 슬롯 위치에 맞춰 출력됨을 검증', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 7턴까지 승패가 조기 결정되지 않도록 안정적인 생존 테스트 덱 구성
    final enrageDecks = <JobClass, List<CardModel>>{
      for (final job in JobClass.values)
        job: List.generate(
          10,
          (i) => CardModel(
            id: 'enrage_${job.name}_$i',
            name: '생존 테스트 ${job.label} $i',
            cost: 2,
            attribute: CardAttribute.water,
            job: job,
            value: job == JobClass.bard
                ? 9000
                : (job == JobClass.wealthy ? 8000 : 1000),
          ),
        ),
    };

    await tester.pumpWidget(
      MaterialApp(
        home: BattleScreen(equippedDecks: enrageDecks),
      ),
    );
    await tester.pumpAndSettle();

    // 턴 종료 탭 후 순차 연출 도중(100ms) 스냅샷 확인
    await tester.tap(find.text('전투개시'));
    await tester.pump(const Duration(milliseconds: 100));

    final cutInFinder = find.byKey(const Key('skill_cutin_positioned'));
    if (cutInFinder.evaluate().isNotEmpty) {
      final posWidget = tester.widget<Positioned>(cutInFinder);
      // 좌측 슬롯 높이는 아군 슬롯(63/152/241) 또는 조작 캐릭터(402) 중 하나여야 함
      expect(
        [63.0, 152.0, 241.0, 402.0],
        contains(posWidget.top),
      );
    }

    await tester.pumpAndSettle();
    expect(find.text('TURN 2'), findsOneWidget);
  });

  testWidgets('7턴 광폭화 돌입 시 화면 중앙에 주의 알림 및 설명 다이얼로그 표시 검증', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 7턴까지 승패가 조기 결정되지 않도록 안정적인 생존 테스트 덱 구성
    final enrageDecks = <JobClass, List<CardModel>>{
      for (final job in JobClass.values)
        job: List.generate(
          10,
          (i) => CardModel(
            id: 'enrage_${job.name}_$i',
            name: '생존 테스트 ${job.label} $i',
            cost: 2,
            attribute: CardAttribute.water,
            job: job,
            value: job == JobClass.bard
                ? 9000
                : (job == JobClass.wealthy ? 8000 : 1000),
          ),
        ),
    };

    await tester.pumpWidget(
      MaterialApp(
        home: BattleScreen(equippedDecks: enrageDecks),
      ),
    );
    await tester.pumpAndSettle();

    // 1턴부터 6턴까지 정산 팝업 없이 연속 턴 진행
    for (int t = 1; t <= 6; t++) {
      final endTurnBtn = find.text('전투개시');
      expect(endTurnBtn, findsOneWidget);
      await tester.tap(endTurnBtn);
      await tester.pumpAndSettle();
    }

    // 6턴 종료 후 7턴 진입 시 화면 중앙에 광폭화 주의 알림 표시 검증
    expect(find.text('주의. 광폭화가 시작합니다!'), findsOneWidget);
    expect(find.textContaining('광폭화 상태에 돌입했습니다!'), findsOneWidget);
    expect(find.textContaining('광폭화 효과:'), findsOneWidget);
    expect(find.textContaining('2~3턴 간격으로 공격력이 20%씩 추가 중첩'), findsOneWidget);
    expect(find.textContaining('대응 가이드:'), findsOneWidget);

    // 알림 다이얼로그 확인 버튼 터치로 닫기
    final noticeConfirmBtn = find.widgetWithText(ElevatedButton, '확인');
    expect(noticeConfirmBtn, findsOneWidget);
    await tester.tap(noticeConfirmBtn);
    await tester.pumpAndSettle();

    // 다이얼로그 닫힌 후 7턴 화면 및 상단 HUD의 광폭화 1스택 (+20%) 표시 검증
    expect(find.text('주의. 광폭화가 시작합니다!'), findsNothing);
    expect(find.text('TURN 7'), findsOneWidget);
    expect(find.textContaining('광폭화 1스택 (+20%)'), findsOneWidget);
  });

  testWidgets('마우스를 적 체력바 위에 올릴 때만 체력 수치가 표시됨을 검증', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 7턴까지 승패가 조기 결정되지 않도록 안정적인 생존 테스트 덱 구성
    final enrageDecks = <JobClass, List<CardModel>>{
      for (final job in JobClass.values)
        job: List.generate(
          10,
          (i) => CardModel(
            id: 'enrage_${job.name}_$i',
            name: '생존 테스트 ${job.label} $i',
            cost: 2,
            attribute: CardAttribute.water,
            job: job,
            value: job == JobClass.bard
                ? 9000
                : (job == JobClass.wealthy ? 8000 : 1000),
          ),
        ),
    };

    await tester.pumpWidget(
      MaterialApp(
        home: BattleScreen(equippedDecks: enrageDecks),
      ),
    );
    await tester.pumpAndSettle();

    // 초기(마우스 미호버) 상태에서는 체력 수치 미표시
    expect(find.text('220000 / 220000 (100%)'), findsNothing);
    expect(find.text('105000 / 105000 (100%)'), findsNothing);
    expect(find.textContaining('220000/'), findsNothing);

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);

    // 본체 체력바 위로 마우스 호버 -> 본체 체력 수치 표시
    final bodyBar = find.byKey(const Key('boss_hp_bar_body'));
    expect(bodyBar, findsOneWidget);
    await gesture.moveTo(tester.getCenter(bodyBar));
    await tester.pumpAndSettle();
    expect(find.text('220000 / 220000 (100%)'), findsOneWidget);
    expect(find.text('105000 / 105000 (100%)'), findsNothing);

    // 무기 체력바 위로 이동 -> 무기 수치 표시 & 본체 수치 숨김
    final weaponBar = find.byKey(const Key('boss_hp_bar_weapon'));
    expect(weaponBar, findsOneWidget);
    await gesture.moveTo(tester.getCenter(weaponBar));
    await tester.pumpAndSettle();
    expect(find.text('105000 / 105000 (100%)'), findsOneWidget);
    expect(find.text('220000 / 220000 (100%)'), findsNothing);

    // 마우스가 체력바 밖으로 나가면 수치 다시 숨김
    await gesture.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(find.text('105000 / 105000 (100%)'), findsNothing);
    expect(find.text('220000 / 220000 (100%)'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
