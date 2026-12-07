import 'dart:math';

import '../models/boss_model.dart';
import '../models/card_model.dart';
import '../models/card_skill_spec.dart';

/// 전투 결과 상태
enum CombatStatus {
  inProgress('전투 진행 중'),
  victory('전투 승리 (보스 토벌)'),
  defeat('전투 패배 (파티 전멸)');

  final String label;
  const CombatStatus(this.label);
}

/// 턴 중 파티원이 선택한 카드 및 타겟 부위/아군 액션
class SelectedCardAction {
  final JobClass job;
  final CardModel card;
  final BossPartType targetPart;
  final JobClass? targetAlly;

  SelectedCardAction({
    required this.job,
    required this.card,
    this.targetPart = BossPartType.body,
    this.targetAlly,
  });

  @override
  String toString() => targetAlly != null
      ? '${job.label}: ${card.name} -> ${targetAlly!.label}'
      : '${job.label}: ${card.name} -> ${targetPart.label}';
}

/// 파티 버프 / 보스 디버프 종류
enum BuffType {
  attackUp('공격력 증가'),
  critUp('치명타 확률 증가'),
  defenseUp('지속 방어막'),
  bossAttackDown('보스 공격력 약화'),
  bossDefenseDown('보스 방어력 감소');

  final String label;
  const BuffType(this.label);
}

/// 턴 지속 버프/디버프 상태 모델
class ActiveBuff {
  final String label;
  final BuffType type;
  final double value;
  int remainingTurns;

  /// 특정 직업 전용 버프 대상 (`null`이면 파티 전체 적용)
  final JobClass? targetJob;

  /// 방어/디버프 적용 피해 채널 (물리 / 마법 / 전체)
  final SkillDamageChannel channel;

  ActiveBuff({
    required this.label,
    required this.type,
    required this.value,
    required this.remainingTurns,
    this.targetJob,
    this.channel = SkillDamageChannel.all,
  });
}

/// 개별 카드 실행 정산 결과
class CardActionResult {
  final JobClass job;
  final CardModel card;
  final BossPartType targetPart;
  final JobClass? targetAlly;
  final int chainCount;
  final double chainMultiplier;
  final double attrMultiplier;
  final int rawValue;
  final int effectiveValue;
  final bool destroyedPart;
  final bool isAoe;
  final bool isCritical;
  final List<String> appliedEffects;
  final String description;

  CardActionResult({
    required this.job,
    required this.card,
    required this.targetPart,
    this.targetAlly,
    required this.chainCount,
    required this.chainMultiplier,
    required this.attrMultiplier,
    required this.rawValue,
    required this.effectiveValue,
    this.destroyedPart = false,
    this.isAoe = false,
    this.isCritical = false,
    this.appliedEffects = const [],
    required this.description,
  });
}

/// 턴 정산 종합 보고서
class CombatTurnReport {
  final int turnNumber;
  final CombatStatus status;
  final Map<CardAttribute, int> chainCounts;
  final List<CardActionResult> actions;
  final List<String> partDestroyedEvents;
  final int totalDamageDealt;
  final int totalHealingDone;
  final int partyDefenseBuff;
  final int bossRawAttack;
  final int bossActualDamage;
  final String bossPatternName;
  final BossAttackKind bossAttackKind;
  final bool isBossAoe;
  final Map<JobClass, int> bossDamagesByJob;
  final int previousEnrageStack;
  final int newEnrageStack;
  final int turnDrawBonus;
  final String? gimmickBannerTitle;
  final String? gimmickBannerSubtitle;
  final List<String> logs;

  CombatTurnReport({
    required this.turnNumber,
    required this.status,
    required this.chainCounts,
    required this.actions,
    required this.partDestroyedEvents,
    required this.totalDamageDealt,
    required this.totalHealingDone,
    required this.partyDefenseBuff,
    required this.bossRawAttack,
    required this.bossActualDamage,
    this.bossPatternName = '',
    this.bossAttackKind = BossAttackKind.physical,
    this.isBossAoe = true,
    this.bossDamagesByJob = const {},
    required this.previousEnrageStack,
    required this.newEnrageStack,
    required this.turnDrawBonus,
    this.gimmickBannerTitle,
    this.gimmickBannerSubtitle,
    required this.logs,
  });
}

/// 파티원의 전투 상태 모델
class PartyMemberState {
  final JobClass job;
  final int maxHp;
  int currentHp;
  int currentAp;
  int maxAp;

  final List<CardModel> drawPile;
  final List<CardModel> hand;
  final List<CardModel> discardPile;
  final List<SelectedCardAction> selectedActions;

  PartyMemberState({
    required this.job,
    required this.maxHp,
    required List<CardModel> initialDeck,
  })  : currentHp = maxHp,
        currentAp = 3,
        maxAp = 3,
        drawPile = List.from(initialDeck),
        hand = [],
        discardPile = [],
        selectedActions = [];

  bool get isDead => currentHp <= 0;
  bool get isAlive => currentHp > 0;
  double get hpRatio => maxHp > 0 ? (currentHp / maxHp).clamp(0.0, 1.0) : 0.0;

  /// 피해 적용 (0 이하 시 사망 처리)
  int takeDamage(int damage) {
    if (isDead || damage <= 0) return 0;
    final actual = damage.clamp(0, currentHp);
    currentHp -= damage;
    if (currentHp < 0) currentHp = 0;
    return actual;
  }

  /// 회복 적용 (최대 HP 한도)
  int heal(int amount) {
    if (isDead || amount <= 0) return 0;
    final missingHp = maxHp - currentHp;
    final actual = amount.clamp(0, missingHp);
    currentHp += actual;
    return actual;
  }
}

/// 순수 Dart로 구현된 4인 파티 보스 레이드 전투 엔진
class CombatEngine {
  static const int maxHandSize = 5;
  static const int maxApLimit = 10;

  /// 가희형 춘향 동요(부호 역전 버프) 발동 기준 턴 누적 피해량
  static const int chunhyangResonanceDamageThreshold = 55000;

  /// 가희형 춘향 동요(부호 역전 버프) 최대 발동 횟수
  static const int chunhyangMaxResonanceCount = 2;

  final Random _random;
  final BossModel boss;
  final Map<JobClass, PartyMemberState> party = {};

  /// 파티에 적용 중인 지속 버프 목록
  final List<ActiveBuff> partyBuffs = [];

  /// 보스에 적용 중인 지속 디버프 목록
  final List<ActiveBuff> bossDebuffs = [];

  int turnNumber = 1;
  CombatStatus combatStatus = CombatStatus.inProgress;

  /// 가희형 춘향 동요(부호 공격력 폭증) 누적 발동 횟수
  int chunhyangResonanceCount = 0;

  /// 현재 파티 공용 공격력 증가율 합산 (최대 +60% 상한)
  double get partyAttackBonusRate {
    final sum = partyBuffs
        .where((b) => b.type == BuffType.attackUp && b.targetJob == null)
        .fold<double>(0.0, (acc, b) => acc + b.value);
    return min(0.60, sum);
  }

  /// 특정 직업에 적용되는 최종 공격력 증가율 (파티 공용 + 직업 전용 보스 기믹 버프)
  double attackBonusRateFor(JobClass job) {
    final jobSpecificSum = partyBuffs
        .where((b) => b.type == BuffType.attackUp && b.targetJob == job)
        .fold<double>(0.0, (acc, b) => acc + b.value);
    return partyAttackBonusRate + min(1.20, jobSpecificSum);
  }

  /// 현재 파티 치명타 확률 (기본 10% + 버프, 최대 75% 상한)
  double get partyCritChance {
    final bonus = partyBuffs
        .where((b) => b.type == BuffType.critUp)
        .fold<double>(0.0, (acc, b) => acc + b.value);
    return min(0.75, 0.10 + bonus);
  }

  /// 이전 턴에서 이어진 지속 방어막 총합 (전체 기준 대표값)
  int get persistentPartyDefense {
    return partyBuffs
        .where((b) => b.type == BuffType.defenseUp)
        .fold<int>(0, (acc, b) => acc + b.value.round());
  }

  /// 보스 공격 유형(물리/마법)에 대응하는 지속 방어막 합산 (일치/전체 100%, 불일치 35%)
  int persistentDefenseFor(BossAttackKind attackKind) {
    final targetChannel = attackKind == BossAttackKind.physical
        ? SkillDamageChannel.physical
        : SkillDamageChannel.magic;
    int total = 0;
    for (final b in partyBuffs) {
      if (b.type != BuffType.defenseUp) continue;
      if (b.channel == SkillDamageChannel.all || b.channel == targetChannel) {
        total += b.value.round();
      } else {
        total += (b.value * 0.35).round();
      }
    }
    return total;
  }

  /// 현재 보스 방어 경감 감소율 합산 (최대 25% 상한)
  double get bossDefenseDownRate {
    final sum = bossDebuffs
        .where((b) => b.type == BuffType.bossDefenseDown)
        .fold<double>(0.0, (acc, b) => acc + b.value);
    return min(0.25, sum);
  }

  /// 다음 광폭화 발동 예정 턴 (기본: 7턴 시작)
  int nextEnrageTurn;

  /// 이번 턴 진입 시 보스 광폭화가 최초 시작되었는지 여부
  bool justTriggeredEnrage = false;

  /// 이번 턴 진입 시 광폭화 스택이 추가 상승했는지 여부
  bool enrageLevelUp = false;

  /// 광폭화 발동 횟수
  int enrageTriggerCount = 0;

  CombatEngine({
    required Map<JobClass, List<CardModel>> decks,
    BossModel? boss,
    Random? random,
    int initialEnrageTurn = 7,
  })  : boss = boss ?? BossModel.createOltrite(),
        _random = random ?? Random(),
        nextEnrageTurn = initialEnrageTurn {
    _initializeParty(decks);
    _startFirstTurn();
  }

  /// 4인 파티 상태 초기화 (Leader 카드 1.5배 보너스 반영 및 HP 산출)
  void _initializeParty(Map<JobClass, List<CardModel>> decks) {
    for (final job in JobClass.values) {
      final deck = decks[job];
      if (deck == null || deck.length != 10) {
        throw ArgumentError('${job.label}의 덱은 정확히 10장이어야 합니다.');
      }

      // 0번 인덱스 리더 카드는 1.5배 보너스 적용
      final processedDeck = <CardModel>[];
      for (int i = 0; i < deck.length; i++) {
        if (i == 0) {
          processedDeck.add(deck[i].applyLeaderBonus());
        } else {
          processedDeck.add(deck[i]);
        }
      }

      // 파티원 최대 HP = 덱 전체 카드의 (value * 5) 합산 (기존 MainDeckScreen 스탯 공식 고증)
      final calculatedHp = processedDeck.fold<int>(
        0,
        (sum, card) => sum + (card.value * 5),
      );

      party[job] = PartyMemberState(
        job: job,
        maxHp: calculatedHp,
        initialDeck: processedDeck,
      );
    }
  }

  /// 1턴 시작: 셔플 및 5장 드로우, 초기 AP 3 세팅
  void _startFirstTurn() {
    turnNumber = 1;
    combatStatus = CombatStatus.inProgress;
    _checkEnrageTrigger();

    for (final member in party.values) {
      member.drawPile.shuffle(_random);
      _drawCardsForMember(member, maxHandSize);
      member.maxAp = _calculateApForTurn(turnNumber);
      member.currentAp = member.maxAp;
      member.selectedActions.clear();
    }
  }

  /// 광폭화 조건 검사 및 스택 증가 (7턴부터 시작, 이후 2~3턴 무작위 간격으로 진행)
  void _checkEnrageTrigger([List<String>? logs]) {
    justTriggeredEnrage = false;
    enrageLevelUp = false;

    if (combatStatus == CombatStatus.inProgress && turnNumber >= nextEnrageTurn) {
      final isFirst = (boss.enrageStack == 0);
      boss.increaseEnrageStack();
      enrageTriggerCount++;

      // 2~3턴 간격으로 다음 광폭화 예정 턴 설정 (현재 턴 + 2 또는 3)
      final interval = 2 + _random.nextInt(2);
      nextEnrageTurn = turnNumber + interval;

      if (isFirst) {
        justTriggeredEnrage = true;
        logs?.add('🔥 [주의] 제 $turnNumber 턴: 보스 광폭화 돌입! (공격력 +20% 증가, 다음 광폭화: 제 $nextEnrageTurn 턴)');
      } else {
        enrageLevelUp = true;
        logs?.add('🔥 제 $turnNumber 턴: 보스 광폭화 ${boss.enrageStack}단계로 격화! (공격력 +${boss.enrageStack * 20}%, 다음 광폭화: 제 $nextEnrageTurn 턴)');
      }
    }
  }

  /// 턴에 따른 AP 계산 (기본 3, 매 턴 +1, 최대 10)
  int _calculateApForTurn(int turn) {
    return (3 + (turn - 1)).clamp(3, maxApLimit);
  }

  /// 특정 파티원 카드 드로우 (손패 상한 5장 엄수, 덱 소진 시 버린 카드 셔플 재활용)
  void _drawCardsForMember(PartyMemberState member, int count) {
    int drawn = 0;
    while (drawn < count && member.hand.length < maxHandSize) {
      if (member.drawPile.isEmpty) {
        if (member.discardPile.isEmpty) {
          // 뽑을 카드가 완전히 없음
          break;
        }
        member.drawPile.addAll(member.discardPile);
        member.drawPile.shuffle(_random);
        member.discardPile.clear();
      }

      final card = member.drawPile.removeAt(0);
      member.hand.add(card);
      drawn++;
    }
  }

  // ==========================================
  // 속성 상성 및 체인 규칙
  // ==========================================

  /// 속성 상성 배율: 불 > 바람 > 물 > 불 (2.0x / 0.5x), 빛 ↔ 어둠 상호 약점 (2.0x)
  static double getAttributeMultiplier(
    CardAttribute attacker,
    CardAttribute defender,
  ) {
    if (attacker == CardAttribute.fire && defender == CardAttribute.wind) {
      return 2.0;
    }
    if (attacker == CardAttribute.wind && defender == CardAttribute.water) {
      return 2.0;
    }
    if (attacker == CardAttribute.water && defender == CardAttribute.fire) {
      return 2.0;
    }
    if (attacker == CardAttribute.light && defender == CardAttribute.dark) {
      return 2.0;
    }
    if (attacker == CardAttribute.dark && defender == CardAttribute.light) {
      return 2.0;
    }
    if (attacker == CardAttribute.wind && defender == CardAttribute.fire) {
      return 0.5;
    }
    if (attacker == CardAttribute.water && defender == CardAttribute.wind) {
      return 0.5;
    }
    if (attacker == CardAttribute.fire && defender == CardAttribute.water) {
      return 0.5;
    }
    return 1.0;
  }

  /// 4명 파티원의 동일 속성 카드 수에 따른 체인 배율 (2체인 1.2배, 3체인 1.5배, 4체인 2.0배)
  static double getChainMultiplier(int chainCount) {
    if (chainCount >= 4) return 2.0;
    if (chainCount == 3) return 1.5;
    if (chainCount == 2) return 1.2;
    return 1.0;
  }

  /// 현재 파티원들이 선택한 카드들의 속성별 체인 개수 (실시간 집계)
  Map<CardAttribute, int> get currentChainCounts {
    final counts = {
      for (final attr in CardAttribute.values) attr: 0,
    };
    for (final member in party.values) {
      for (final action in member.selectedActions) {
        counts[action.card.attribute] =
            (counts[action.card.attribute] ?? 0) + 1;
      }
    }
    return counts;
  }

  /// 현재 선택된 카드 중 파티 전체의 누적 drawBonus 합산
  int get currentPendingDrawBonus {
    int total = 0;
    for (final member in party.values) {
      for (final action in member.selectedActions) {
        total += action.card.drawBonus;
      }
    }
    return total;
  }

  // ==========================================
  // 카드 선택 및 AP 관리
  // ==========================================

  /// 카드를 선택 가능한지 검증
  bool canSelectCard(JobClass job, CardModel card) {
    final member = party[job];
    if (member == null || member.isDead) return false;
    if (!member.hand.contains(card)) return false;
    if (member.selectedActions.any((a) => a.card.id == card.id)) return false;
    return member.currentAp >= card.cost;
  }

  /// 카드 사용 우선순위 반환: 버프=힐(0) > 디버프(1) > 딜(2)
  static int actionPriority(CardModel card) {
    if (card.isDefenseCard || card.isHealCard || card.isSelfBuffCard) return 0;
    if (card.isDebuffCard) return 1;
    return 2;
  }

  /// 카드 선택 (AP 차감 및 선택 목록 추가)
  bool selectCard(
    JobClass job,
    CardModel card, {
    BossPartType targetPart = BossPartType.body,
    JobClass? targetAlly,
  }) {
    if (!canSelectCard(job, card)) return false;

    final member = party[job]!;
    member.currentAp -= card.cost;
    member.selectedActions.add(
      SelectedCardAction(
        job: job,
        card: card,
        targetPart: targetPart,
        targetAlly: targetAlly,
      ),
    );
    return true;
  }

  /// 카드 선택 취소 (AP 반환 및 선택 목록에서 제거)
  bool deselectCard(JobClass job, CardModel card) {
    final member = party[job];
    if (member == null) return false;

    final index = member.selectedActions.indexWhere(
      (a) => a.card.id == card.id,
    );
    if (index == -1) return false;

    member.selectedActions.removeAt(index);
    member.currentAp += card.cost;
    return true;
  }

  /// 특정 직업의 모든 선택 취소
  void clearSelection(JobClass job) {
    final member = party[job];
    if (member == null) return;
    for (final action in member.selectedActions) {
      member.currentAp += action.card.cost;
    }
    member.selectedActions.clear();
  }

  // ==========================================
  // AI 동료 자동 선택 로직
  // ==========================================

  /// 직업별 AI 규칙에 따른 자동 카드 선택
  void autoSelectForJob(JobClass job) {
    final member = party[job];
    if (member == null || member.isDead) return;

    clearSelection(job);

    switch (job) {
      case JobClass.bard:
        _autoSelectBard(member);
        break;
      case JobClass.wealthy:
        _autoSelectWealthy(member);
        break;
      case JobClass.thief:
        _autoSelectThief(member);
        break;
      case JobClass.mercenary:
        _autoSelectMercenary(member);
        break;
    }
  }

  /// 플레이어를 제외한 모든 AI 동료 자동 선택 (playerJob이 null이면 4명 전원 AI)
  void autoSelectAllAI({JobClass? playerJob}) {
    for (final job in JobClass.values) {
      if (job != playerJob) {
        autoSelectForJob(job);
      }
    }
  }

  /// 가희 AI: 아군 중 HP 70% 이하 존재 시 힐 카드 최우선 선택
  void _autoSelectBard(PartyMemberState member) {
    final hasLowHpAlly = party.values.any((m) => m.isAlive && m.hpRatio <= 0.70);

    final availableCards = List<CardModel>.from(member.hand);

    if (hasLowHpAlly) {
      // 힐 카드를 수치 높은 순으로 우선 정렬
      availableCards.sort((a, b) {
        if (a.isHealCard && !b.isHealCard) return -1;
        if (!a.isHealCard && b.isHealCard) return 1;
        return b.value.compareTo(a.value);
      });
    } else {
      // 힐이 급하지 않으면 수치 높은 순
      availableCards.sort((a, b) => b.value.compareTo(a.value));
    }

    _pickCardsWithinAp(member, availableCards, _pickBestTarget(CardAttribute.wind));
  }

  /// 부호 AI: 아군 손패가 3장 이하일 때 drawBonus 카드 또는 방어 카드 우선
  void _autoSelectWealthy(PartyMemberState member) {
    final hasLowHandAlly = party.values.any(
      (m) => m.isAlive && m.hand.length <= 3,
    );

    final availableCards = List<CardModel>.from(member.hand);

    if (hasLowHandAlly) {
      // drawBonus 카드 최우선 -> 방어 카드 우선 -> 수치 높은 순
      availableCards.sort((a, b) {
        if (a.drawBonus > 0 && b.drawBonus == 0) return -1;
        if (a.drawBonus == 0 && b.drawBonus > 0) return 1;
        if (a.drawBonus != b.drawBonus) return b.drawBonus.compareTo(a.drawBonus);
        if (a.isDefenseCard && !b.isDefenseCard) return -1;
        if (!a.isDefenseCard && b.isDefenseCard) return 1;
        return b.value.compareTo(a.value);
      });
    } else {
      // 방어 카드 우선 -> 수치 높은 순
      availableCards.sort((a, b) {
        if (a.isDefenseCard && !b.isDefenseCard) return -1;
        if (!a.isDefenseCard && b.isDefenseCard) return 1;
        return b.value.compareTo(a.value);
      });
    }

    _pickCardsWithinAp(member, availableCards, _pickBestTarget(CardAttribute.fire));
  }

  /// 도적 AI: 보유 AP 내 고코스트 / 고수치 카드 우선 (마법 공격/디버프 극대화)
  void _autoSelectThief(PartyMemberState member) {
    final availableCards = List<CardModel>.from(member.hand)
      ..sort((a, b) {
        // 코스트와 수치 종합 우선도
        final scoreA = (a.cost * 10000) + a.value;
        final scoreB = (b.cost * 10000) + b.value;
        return scoreB.compareTo(scoreA);
      });

    // 도적은 무기 공격력 디버프 및 파괴를 위해 무기 우선 타겟팅 (단일 보스면 본체)
    final target = (!boss.isSinglePart && !boss.isWeaponDestroyed)
        ? BossPartType.weapon
        : BossPartType.body;
    _pickCardsWithinAp(member, availableCards, target);
  }

  /// 용병 AI: 약점 속성 및 고데미지 물리 공격 카드 우선
  void _autoSelectMercenary(PartyMemberState member) {
    final target = _pickBestTarget(CardAttribute.fire);
    final targetAttr = boss.getPart(target).attribute;

    final availableCards = List<CardModel>.from(member.hand)
      ..sort((a, b) {
        final multA = getAttributeMultiplier(a.attribute, targetAttr);
        final multB = getAttributeMultiplier(b.attribute, targetAttr);
        final scoreA = (a.value * multA).round();
        final scoreB = (b.value * multB).round();
        return scoreB.compareTo(scoreA);
      });

    _pickCardsWithinAp(member, availableCards, target);
  }

  /// 최선의 보스 타겟 부위 결정 (단일 보스면 본체, 3부위 보스는 무기 > 방패 > 본체 순)
  BossPartType _pickBestTarget(CardAttribute attackerAttr) {
    if (boss.isSinglePart) return BossPartType.body;
    if (!boss.isWeaponDestroyed) return BossPartType.weapon;
    if (!boss.isShieldDestroyed) return BossPartType.shield;
    return BossPartType.body;
  }

  /// AP 한도 내에서 카드를 순차적으로 선택
  void _pickCardsWithinAp(
    PartyMemberState member,
    List<CardModel> sortedCards,
    BossPartType target,
  ) {
    for (final card in sortedCards) {
      if (canSelectCard(member.job, card)) {
        selectCard(member.job, card, targetPart: target);
      }
    }
  }

  // ==========================================
  // 턴 종료 정산 (resolveTurn)
  // ==========================================

  /// 한 턴의 액션을 일괄 정산하고 다음 턴을 준비합니다.
  CombatTurnReport resolveTurn() {
    if (combatStatus != CombatStatus.inProgress) {
      throw StateError('전투가 이미 종료된 상태입니다 ($combatStatus).');
    }

    final logs = <String>[];
    final partDestroyedEvents = <String>[];
    final actionResults = <CardActionResult>[];

    logs.add('=== 제 $turnNumber 턴 전투 정산 시작 ===');

    // 1. 체인 수 집계 (4명이 낸 동일 속성 카드 수)
    final chainCounts = {
      for (final attr in CardAttribute.values) attr: 0,
    };

    int turnDrawBonusTotal = 0;

    for (final member in party.values) {
      for (final action in member.selectedActions) {
        chainCounts[action.card.attribute] =
            (chainCounts[action.card.attribute] ?? 0) + 1;
        turnDrawBonusTotal += action.card.drawBonus;
      }
    }

    logs.add(
      '체인 현황: 불(${chainCounts[CardAttribute.fire]}), '
      '바람(${chainCounts[CardAttribute.wind]}), '
      '물(${chainCounts[CardAttribute.water]}), '
      '빛(${chainCounts[CardAttribute.light]}), '
      '어둠(${chainCounts[CardAttribute.dark]})',
    );

    int physicalPartyDefense = persistentDefenseFor(BossAttackKind.physical);
    int magicPartyDefense = persistentDefenseFor(BossAttackKind.magic);
    if (physicalPartyDefense > 0 || magicPartyDefense > 0) {
      logs.add(
        '지속 방어막 유지: 물방 +$physicalPartyDefense / 마방 +$magicPartyDefense 적용',
      );
    }
    int totalDamageDealt = 0;
    int totalHealingDone = 0;
    int physicalDebuffReduction = 0;
    int magicDebuffReduction = 0;

    // 2. 파티원 액션 수집 후 우선순위 정렬 (버프=힐 > 디버프 > 딜)
    final executionOrder = [
      JobClass.wealthy,
      JobClass.bard,
      JobClass.thief,
      JobClass.mercenary,
    ];

    final queuedEntries = <({int orderIndex, SelectedCardAction action})>[];
    var seq = 0;
    for (final job in executionOrder) {
      final member = party[job]!;
      if (member.isDead) continue;
      for (final action in member.selectedActions) {
        queuedEntries.add((orderIndex: seq++, action: action));
      }
    }
    queuedEntries.sort((a, b) {
      final prioCompare = actionPriority(a.action.card)
          .compareTo(actionPriority(b.action.card));
      if (prioCompare != 0) return prioCompare;
      return a.orderIndex.compareTo(b.orderIndex);
    });

    for (final entry in queuedEntries) {
      final action = entry.action;
      final job = action.job;
      final card = action.card;
      final spec = card.skillSpec;
      final chain = chainCounts[card.attribute] ?? 1;
      final chainMult = getChainMultiplier(chain);
      final chainBonusMult =
          (spec.chainBonusThreshold > 0 && chain >= spec.chainBonusThreshold)
              ? 1.20
              : 1.0;

      // 타겟 부위 확인 (이미 파괴된 부위라면 본체로 자동 리디렉션)
      var targetType = action.targetPart;
      if (boss.getPart(targetType).isDestroyed && !boss.isDefeated) {
        targetType = BossPartType.body;
      }
      final targetPart = boss.getPart(targetType);
      final appliedEffects = <String>[];
      if (chainBonusMult > 1.0) {
        appliedEffects.add('${spec.chainBonusThreshold}C강화');
      }

      if (card.isDefenseCard) {
        // 부호: 물리/마법/전체 방어 버프 (일치 채널 100%, 타 채널 35% 보조 경감)
        final defValue = (card.value * chainMult * chainBonusMult).round();
        final crossDefValue = (defValue * 0.35).round();
        switch (spec.defenseChannel) {
          case SkillDamageChannel.physical:
            physicalPartyDefense += defValue;
            magicPartyDefense += crossDefValue;
          case SkillDamageChannel.magic:
            magicPartyDefense += defValue;
            physicalPartyDefense += crossDefValue;
          case SkillDamageChannel.all:
            physicalPartyDefense += defValue;
            magicPartyDefense += defValue;
        }
        appliedEffects.add(spec.defenseChannel.defenseTag);

        if (spec.isMultiTurnDefense) {
          final carryDef = (defValue * 0.5).round();
          partyBuffs.add(
            ActiveBuff(
              label: '${spec.defenseChannel.defenseTag} +$carryDef',
              type: BuffType.defenseUp,
              value: carryDef.toDouble(),
              remainingTurns: 2,
              channel: spec.defenseChannel,
            ),
          );
          appliedEffects.add('2T방어');
        }

        final targetNote =
            action.targetAlly != null ? ' [대상: ${action.targetAlly!.label}]' : '';
        final effectNote =
            appliedEffects.isEmpty ? '' : ' [${appliedEffects.join(', ')}]';
        final result = CardActionResult(
          job: job,
          card: card,
          targetPart: targetType,
          targetAlly: action.targetAlly,
          chainCount: chain,
          chainMultiplier: chainMult,
          attrMultiplier: 1.0,
          rawValue: card.value,
          effectiveValue: defValue,
          appliedEffects: appliedEffects,
          description:
              '${job.label}의 방어막 전개: +$defValue 방어력 획득 ($chain체인)$targetNote$effectNote',
        );
        actionResults.add(result);
        logs.add(result.description);
      } else if (card.isHealCard) {
        // 가희: 아군 전체 회복 + 지정 아군 10% 집중 회복 보너스
        final healValue = (card.value * chainMult * chainBonusMult).round();
        int healedInThisCard = 0;
        for (final ally in party.values) {
          if (ally.isAlive) {
            final focusedBonus =
                (action.targetAlly == ally.job) ? (healValue * 0.1).round() : 0;
            healedInThisCard += ally.heal(healValue + focusedBonus);
          }
        }
        totalHealingDone += healedInThisCard;

        if (spec.attackBuffPercent > 0) {
          partyBuffs.add(
            ActiveBuff(
              label: '공격력 +${(spec.attackBuffPercent * 100).round()}%',
              type: BuffType.attackUp,
              value: spec.attackBuffPercent,
              remainingTurns: spec.buffDurationTurns + 1,
            ),
          );
          appliedEffects.add('공지원');
        }

        final targetNote =
            action.targetAlly != null ? ' [대상: ${action.targetAlly!.label}]' : '';
        final effectNote =
            appliedEffects.isEmpty ? '' : ' [${appliedEffects.join(', ')}]';
        final result = CardActionResult(
          job: job,
          card: card,
          targetPart: targetType,
          targetAlly: action.targetAlly,
          chainCount: chain,
          chainMultiplier: chainMult,
          attrMultiplier: 1.0,
          rawValue: card.value,
          effectiveValue: healValue,
          appliedEffects: appliedEffects,
          description:
              '${job.label}의 전체 치유: 아군 전원 $healValue 회복 ($chain체인)$targetNote$effectNote',
        );
        actionResults.add(result);
        logs.add(result.description);
      } else if (card.isSelfBuffCard) {
        // 용병 순수 공격 버프 카드: 파티/자신 공격력 강화 버프 적용
        final buffRate = spec.attackBuffPercent > 0
            ? spec.attackBuffPercent
            : (card.value >= 7000 ? 0.25 : 0.15);
        final effectiveBuff = (card.value * chainMult * chainBonusMult).round();
        partyBuffs.add(
          ActiveBuff(
            label: '공격력 +${(buffRate * 100).round()}%',
            type: BuffType.attackUp,
            value: buffRate,
            remainingTurns: spec.buffDurationTurns + 1,
          ),
        );
        appliedEffects.add('공버프');
        final targetNote =
            action.targetAlly != null ? ' [대상: ${action.targetAlly!.label}]' : '';
        final result = CardActionResult(
          job: job,
          card: card,
          targetPart: targetType,
          targetAlly: action.targetAlly,
          chainCount: chain,
          chainMultiplier: chainMult,
          attrMultiplier: 1.0,
          rawValue: card.value,
          effectiveValue: effectiveBuff,
          appliedEffects: appliedEffects,
          description:
              '${job.label}의 공격 강화: 공격력 +${(buffRate * 100).round()}% ($chain체인)$targetNote',
        );
        actionResults.add(result);
        logs.add(result.description);
      } else {
          // 도적/공용/용병: 공격 및 보조 버프·디버프 처리
          final isDebuff = card.isDebuffCard;

          if (spec.attackBuffPercent > 0) {
            partyBuffs.add(
              ActiveBuff(
                label: '공격력 +${(spec.attackBuffPercent * 100).round()}%',
                type: BuffType.attackUp,
                value: spec.attackBuffPercent,
                remainingTurns: spec.buffDurationTurns + 1,
              ),
            );
            appliedEffects.add('공+${(spec.attackBuffPercent * 100).round()}%');
          }
          if (spec.critChanceBonus > 0) {
            partyBuffs.add(
              ActiveBuff(
                label: '크리 +${(spec.critChanceBonus * 100).round()}%',
                type: BuffType.critUp,
                value: spec.critChanceBonus,
                remainingTurns: spec.buffDurationTurns + 1,
              ),
            );
            appliedEffects.add('크리+');
          }
          if (spec.defenseDownRate > 0) {
            bossDebuffs.add(
              ActiveBuff(
                label: '방어감소 -${(spec.defenseDownRate * 100).round()}%',
                type: BuffType.bossDefenseDown,
                value: spec.defenseDownRate,
                remainingTurns: spec.buffDurationTurns + 1,
              ),
            );
            appliedEffects.add('방깎');
          }

          final isCritical = _random.nextDouble() < partyCritChance;
          final critMult = isCritical ? 1.35 : 1.0;
          if (isCritical) {
            appliedEffects.add('CRIT');
          }

          final effectiveReduction = max(
            0.0,
            boss.defenseReduction - bossDefenseDownRate,
          );

          int totalCardDamage = 0;
          bool brokeAnyPart = false;
          double repAttrMult =
              getAttributeMultiplier(card.attribute, targetPart.attribute);

          final effectiveAttackBonusRate = attackBonusRateFor(job);

          if (spec.isAoe) {
            appliedEffects.add('AOE');
            final targets = List<BossPartModel>.from(boss.activeParts);
            for (final part in targets) {
              final partAttrMult =
                  getAttributeMultiplier(card.attribute, part.attribute);
              double dmg = card.value *
                  (1.0 + effectiveAttackBonusRate) *
                  chainMult *
                  partAttrMult *
                  chainBonusMult *
                  critMult *
                  0.72;
              if (!boss.isShieldDestroyed) {
                dmg *= (1.0 - effectiveReduction);
              }
              final wasAlive = !part.isDestroyed;
              final actualDmg = part.takeDamage(dmg.round());
              totalCardDamage += actualDmg;
              if (wasAlive && part.isDestroyed) {
                brokeAnyPart = true;
              }
              if (part.type == targetType) {
                repAttrMult = partAttrMult;
              }
            }
          } else {
            double dmg = card.value *
                (1.0 + effectiveAttackBonusRate) *
                chainMult *
                repAttrMult *
                chainBonusMult *
                critMult;
            if (!boss.isShieldDestroyed) {
              dmg *= (1.0 - effectiveReduction);
            }
            final wasAlive = !targetPart.isDestroyed;
            totalCardDamage = targetPart.takeDamage(dmg.round());
            brokeAnyPart = wasAlive && targetPart.isDestroyed;
          }

          totalDamageDealt += totalCardDamage;

          int debuffAmt = 0;
          if (isDebuff) {
            debuffAmt = (card.value * 0.20 * chainMult * chainBonusMult).round();
            final crossDebuffAmt = (debuffAmt * 0.35).round();
            switch (spec.debuffChannel) {
              case SkillDamageChannel.physical:
                physicalDebuffReduction += debuffAmt;
                magicDebuffReduction += crossDebuffAmt;
              case SkillDamageChannel.magic:
                magicDebuffReduction += debuffAmt;
                physicalDebuffReduction += crossDebuffAmt;
              case SkillDamageChannel.all:
                physicalDebuffReduction += debuffAmt;
                magicDebuffReduction += debuffAmt;
            }
            if (spec.debuffChannel != SkillDamageChannel.all) {
              appliedEffects.add(spec.debuffChannel.debuffTag);
            }
          }

          final effectNote =
              appliedEffects.isEmpty ? '' : ' [${appliedEffects.join(', ')}]';
          final targetLabel = spec.isAoe ? '적 전체' : targetPart.name;
          final desc = isDebuff
              ? '${job.label}의 마법공격 및 약화: $targetLabel에 $totalCardDamage 데미지, 공격력 -$debuffAmt 약화 ($chain체인, 상성 ${repAttrMult}x)$effectNote'
              : '${job.label}의 ${spec.isMagicAttack ? '마법' : '물리'}타격: $targetLabel에 $totalCardDamage 데미지! ($chain체인, 상성 ${repAttrMult}x)$effectNote';

          final result = CardActionResult(
            job: job,
            card: card,
            targetPart: targetType,
            chainCount: chain,
            chainMultiplier: chainMult,
            attrMultiplier: repAttrMult,
            rawValue: card.value,
            effectiveValue: totalCardDamage,
            destroyedPart: brokeAnyPart,
            isAoe: spec.isAoe,
            isCritical: isCritical,
            appliedEffects: appliedEffects,
            description: desc,
          );
          actionResults.add(result);
          logs.add(result.description);
        }

        // 보스 부위 신규 파괴 체크
        _checkPartDestruction(logs, partDestroyedEvents);

        // 보스 본체 파괴 시 즉시 승리
        if (boss.isDefeated) {
          combatStatus = CombatStatus.victory;
          logs.add('★ 보스의 본체가 파괴되었습니다! 아군 파티의 승리! ★');
          break;
        }
      }

    final pattern = boss.getPatternForTurn(turnNumber);
    final int matchedPartyDefense = pattern.attackKind == BossAttackKind.physical
        ? physicalPartyDefense
        : magicPartyDefense;
    final int matchedDebuffReduction =
        pattern.attackKind == BossAttackKind.physical
            ? physicalDebuffReduction
            : magicDebuffReduction;
    int bossRawAttack = 0;
    int actualBossDamage = 0;
    final bossDamagesByJob = <JobClass, int>{};
    String? gimmickBannerTitle;
    String? gimmickBannerSubtitle;

    // 3. 보스 반격 (본체가 살아남은 경우에만 실행)
    if (!boss.isDefeated) {
      if (boss.id == BossId.windDragon) {
        if (turnNumber.isEven) {
          boss.increaseSelfBuffStack();
          logs.add(
            '🌪 [질풍 공명!] 윈드 드래곤의 공격력이 +10% 상승합니다! (자가버프 ${boss.selfBuffStack}중첩)',
          );
        } else if (turnNumber == 1) {
          logs.add('🐾 [질풍의 기운] 윈드 드래곤이 다음 턴 강력한 공격을 준비합니다!');
        }
      }

      bossRawAttack = (boss.calculateTurnAttack() * pattern.patternMultiplier).round();

      // 도적 물리/마법 디버프 적용
      final int effectiveBossAttack = max(0, bossRawAttack - matchedDebuffReduction);

      // 가희형 춘향 고유 기믹 1: 모든 공격이 아군 방어력의 70%를 관통 (방어 효율 30%)
      final int appliedPartyDefense = boss.id == BossId.chunhyang
          ? (matchedPartyDefense * 0.3).round()
          : matchedPartyDefense;
      if (boss.id == BossId.chunhyang && matchedPartyDefense > 0) {
        logs.add(
          '❄️ [방어 관통!] 가희형 춘향의 한빙 공명이 아군 방어막의 70%를 관통합니다! (방어 $matchedPartyDefense → $appliedPartyDefense)',
        );
        gimmickBannerTitle = 'DEFENSE PIERCE 70%';
        gimmickBannerSubtitle = '춘향의 한빙 공명이 방어막의 70%를 관통했습니다!';
      }

      // 가희형 춘향 고유 기믹 2: 거센 공세(턴 피해 55,000+ 또는 부위 파괴) 시 동요 → 부호 공격력 +60% 부여 (최대 2회)
      if (boss.id == BossId.chunhyang &&
          chunhyangResonanceCount < chunhyangMaxResonanceCount &&
          (totalDamageDealt >= chunhyangResonanceDamageThreshold ||
              partDestroyedEvents.isNotEmpty)) {
        chunhyangResonanceCount++;
        partyBuffs.add(
          ActiveBuff(
            label: '춘향의 동요 · 부호 공+60%',
            type: BuffType.attackUp,
            value: 0.60,
            remainingTurns: 3,
            targetJob: JobClass.wealthy,
          ),
        );
        logs.add(
          '✨ [춘향의 동요! ($chunhyangResonanceCount/$chunhyangMaxResonanceCount)] '
          '거센 공세에 춘향이 흔들리며 부호의 공격력이 폭증합니다! (부호 공격력 +60%, 2턴)',
        );
        gimmickBannerTitle =
            'CHUNHYANG RESONANCE ($chunhyangResonanceCount/$chunhyangMaxResonanceCount)';
        gimmickBannerSubtitle =
            '춘향이 거센 공세에 동요하여 부호의 공격력이 +60% 폭증했습니다!';
      }

      // 부호 물리/마법 방어막 적용 후 최종 파티 피해 산출
      actualBossDamage = max(0, effectiveBossAttack - appliedPartyDefense);

      if (pattern.isAoe) {
        logs.add(
          '보스 패턴 [${pattern.name} (${pattern.attackKind.label})]: '
          '기본 $bossRawAttack -> ${pattern.attackKind.label}디버프(-$matchedDebuffReduction) -> '
          '${pattern.attackKind.label}방어(-$appliedPartyDefense) = '
          '파티원 전원 $actualBossDamage 피해',
        );
        for (final member in party.values) {
          if (member.isAlive) {
            final taken = member.takeDamage(actualBossDamage);
            bossDamagesByJob[member.job] = taken;
            if (member.isDead) {
              logs.add('☠ ${member.job.label}이(가) 보스의 공격에 쓰러졌습니다!');
            }
          }
        }
      } else {
        final aliveMembers = party.values.where((m) => m.isAlive).toList();
        if (aliveMembers.isNotEmpty) {
          final targetMember = aliveMembers[_random.nextInt(aliveMembers.length)];
          final taken = targetMember.takeDamage(actualBossDamage);
          bossDamagesByJob[targetMember.job] = taken;
          logs.add(
            '보스 패턴 [${pattern.name} (${pattern.attackKind.label})]: '
            '${targetMember.job.label}에게 $actualBossDamage 단일 피해 '
            '(${pattern.attackKind.label}디버프 -$matchedDebuffReduction, ${pattern.attackKind.label}방어 -$appliedPartyDefense)',
          );
          if (targetMember.isDead) {
            logs.add('☠ ${targetMember.job.label}이(가) 보스의 공격에 쓰러졌습니다!');
          }
        }
      }

      // 파티 전멸 체크
      if (party.values.every((m) => m.isDead)) {
        combatStatus = CombatStatus.defeat;
        logs.add('파티 전원이 쓰러졌습니다... 패배!');
      }
    }

    final currentTurn = turnNumber;
    final prevEnrage = boss.enrageStack;

    // 4. 보스 광폭화 상태 로깅 (현재 턴 보스에 적용된 광폭화 배율 안내)
    if (boss.enrageStack > 0) {
      logs.add('보스 현재 광폭화 상태: ${boss.enrageStack}단계 (공격력 +${boss.enrageStack * 20}% 적용 중)');
    }

    // 5. 다음 턴 준비 (카드 버리기, AP 충전, 드로우, 다음 턴 광폭화 체크)
    _prepareNextTurn(turnDrawBonusTotal, logs);

    return CombatTurnReport(
      turnNumber: currentTurn,
      status: combatStatus,
      chainCounts: chainCounts,
      actions: actionResults,
      partDestroyedEvents: partDestroyedEvents,
      totalDamageDealt: totalDamageDealt,
      totalHealingDone: totalHealingDone,
      partyDefenseBuff: matchedPartyDefense,
      bossRawAttack: bossRawAttack,
      bossActualDamage: actualBossDamage,
      bossPatternName: pattern.name,
      bossAttackKind: pattern.attackKind,
      isBossAoe: pattern.isAoe,
      bossDamagesByJob: bossDamagesByJob,
      previousEnrageStack: prevEnrage,
      newEnrageStack: boss.enrageStack,
      turnDrawBonus: turnDrawBonusTotal,
      gimmickBannerTitle: gimmickBannerTitle,
      gimmickBannerSubtitle: gimmickBannerSubtitle,
      logs: logs,
    );
  }

  /// 보스 부위 파괴 여부 검사 및 안내 메시지 생성
  void _checkPartDestruction(List<String> logs, List<String> events) {
    if (boss.isSinglePart) return;
    if (boss.weapon.isDestroyed && !events.contains('weapon')) {
      events.add('weapon');
      logs.add(boss.weaponDestroyMessage);
    }
    if (boss.shield.isDestroyed && !events.contains('shield')) {
      events.add('shield');
      logs.add(boss.shieldDestroyMessage);
    }
  }

  /// 다음 턴 준비: 손패 및 사용 카드 정리, 버프 턴 경과, AP 회복, 드로우 진행 및 다음 턴 광폭화 트리거
  void _prepareNextTurn(int previousTurnDrawBonus, [List<String>? logs]) {
    for (final member in party.values) {
      // 사용한 카드를 손패에서 제거하고 버린 카드 더미로 이동
      for (final action in member.selectedActions) {
        member.hand.removeWhere((c) => c.id == action.card.id);
        member.discardPile.add(action.card);
      }
      member.selectedActions.clear();
    }

    if (combatStatus == CombatStatus.inProgress) {
      // 지속 버프/디버프 잔여 턴 차감 및 만료 제거
      for (final b in partyBuffs) {
        b.remainingTurns--;
      }
      partyBuffs.removeWhere((b) => b.remainingTurns <= 0);

      for (final d in bossDebuffs) {
        d.remainingTurns--;
      }
      bossDebuffs.removeWhere((d) => d.remainingTurns <= 0);

      turnNumber++;
      _checkEnrageTrigger(logs);
      final nextAp = _calculateApForTurn(turnNumber);

      // 드로우 장수 = 기본 1장 + 이전 턴 누적 drawBonus (최대 손패 5장 상한 엄수)
      final drawCount = 1 + previousTurnDrawBonus;
      if (previousTurnDrawBonus > 0) {
        logs?.add(
          '🃏 [드로우 보너스 +$previousTurnDrawBonus] 다음 턴 아군 전원 최대 $drawCount장 드로우 (손패 상한 $maxHandSize장)!',
        );
      }

      for (final member in party.values) {
        if (member.isAlive) {
          member.maxAp = nextAp;
          member.currentAp = nextAp;
          _drawCardsForMember(member, drawCount);
        }
      }
    }
  }
}
