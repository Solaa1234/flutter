import 'dart:math';

import '../models/boss_model.dart';
import '../models/card_model.dart';

enum CombatStatus {
  inProgress('전투 진행 중'),
  victory('전투 승리 (보스 토벌)'),
  defeat('전투 패배 (파티 전멸)');

  final String label;
  const CombatStatus(this.label);
}

class SelectedCardAction {
  final JobClass job;
  final CardModel card;
  final BossPartType targetPart;

  SelectedCardAction({
    required this.job,
    required this.card,
    this.targetPart = BossPartType.body,
  });

  @override
  String toString() => '${job.label}: ${card.name} -> ${targetPart.label}';
}

enum BuffType {
  attackUp('공격력 증가'),
  critUp('치명타 확률 증가'),
  defenseUp('지속 방어막'),
  bossAttackDown('보스 공격력 약화'),
  bossDefenseDown('보스 방어력 감소');

  final String label;
  const BuffType(this.label);
}

class ActiveBuff {
  final String label;
  final BuffType type;
  final double value;
  int remainingTurns;

  ActiveBuff({
    required this.label,
    required this.type,
    required this.value,
    required this.remainingTurns,
  });
}

class CardActionResult {
  final JobClass job;
  final CardModel card;
  final BossPartType targetPart;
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
    required this.logs,
  });
}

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

  int takeDamage(int damage) {
    if (isDead || damage <= 0) return 0;
    final actual = damage.clamp(0, currentHp);
    currentHp -= damage;
    if (currentHp < 0) currentHp = 0;
    return actual;
  }

  int heal(int amount) {
    if (isDead || amount <= 0) return 0;
    final missingHp = maxHp - currentHp;
    final actual = amount.clamp(0, missingHp);
    currentHp += actual;
    return actual;
  }
}

class CombatEngine {
  static const int maxHandSize = 5;
  static const int maxApLimit = 10;

  final Random _random;
  final BossModel boss;
  final Map<JobClass, PartyMemberState> party = {};

  final List<ActiveBuff> partyBuffs = [];

  final List<ActiveBuff> bossDebuffs = [];

  int turnNumber = 1;
  CombatStatus combatStatus = CombatStatus.inProgress;

  double get partyAttackBonusRate {
    final sum = partyBuffs
        .where((b) => b.type == BuffType.attackUp)
        .fold<double>(0.0, (acc, b) => acc + b.value);
    return min(0.60, sum);
  }

  double get partyCritChance {
    final bonus = partyBuffs
        .where((b) => b.type == BuffType.critUp)
        .fold<double>(0.0, (acc, b) => acc + b.value);
    return min(0.75, 0.10 + bonus);
  }

  int get persistentPartyDefense {
    return partyBuffs
        .where((b) => b.type == BuffType.defenseUp)
        .fold<int>(0, (acc, b) => acc + b.value.round());
  }

  double get bossDefenseDownRate {
    final sum = bossDebuffs
        .where((b) => b.type == BuffType.bossDefenseDown)
        .fold<double>(0.0, (acc, b) => acc + b.value);
    return min(0.25, sum);
  }

  int nextEnrageTurn;

  bool justTriggeredEnrage = false;

  bool enrageLevelUp = false;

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

  void _initializeParty(Map<JobClass, List<CardModel>> decks) {
    for (final job in JobClass.values) {
      final deck = decks[job];
      if (deck == null || deck.length != 10) {
        throw ArgumentError('${job.label}의 덱은 정확히 10장이어야 합니다.');
      }

      final processedDeck = <CardModel>[];
      for (int i = 0; i < deck.length; i++) {
        if (i == 0) {
          processedDeck.add(deck[i].applyLeaderBonus());
        } else {
          processedDeck.add(deck[i]);
        }
      }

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

  void _checkEnrageTrigger([List<String>? logs]) {
    justTriggeredEnrage = false;
    enrageLevelUp = false;

    if (combatStatus == CombatStatus.inProgress && turnNumber >= nextEnrageTurn) {
      final isFirst = (boss.enrageStack == 0);
      boss.increaseEnrageStack();
      enrageTriggerCount++;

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

  int _calculateApForTurn(int turn) {
    return (3 + (turn - 1)).clamp(3, maxApLimit);
  }

  void _drawCardsForMember(PartyMemberState member, int count) {
    int drawn = 0;
    while (drawn < count && member.hand.length < maxHandSize) {
      if (member.drawPile.isEmpty) {
        if (member.discardPile.isEmpty) {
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

  static double getChainMultiplier(int chainCount) {
    if (chainCount >= 4) return 2.0;
    if (chainCount == 3) return 1.5;
    if (chainCount == 2) return 1.2;
    return 1.0;
  }

  Map<CardAttribute, int> get currentChainCounts {
    final counts = {
      CardAttribute.fire: 0,
      CardAttribute.wind: 0,
      CardAttribute.water: 0,
    };
    for (final member in party.values) {
      for (final action in member.selectedActions) {
        counts[action.card.attribute] =
            (counts[action.card.attribute] ?? 0) + 1;
      }
    }
    return counts;
  }

  int get currentPendingDrawBonus {
    int total = 0;
    for (final member in party.values) {
      for (final action in member.selectedActions) {
        total += action.card.drawBonus;
      }
    }
    return total;
  }

  bool canSelectCard(JobClass job, CardModel card) {
    final member = party[job];
    if (member == null || member.isDead) return false;
    if (!member.hand.contains(card)) return false;
    if (member.selectedActions.any((a) => a.card.id == card.id)) return false;
    return member.currentAp >= card.cost;
  }

  bool selectCard(
    JobClass job,
    CardModel card, {
    BossPartType targetPart = BossPartType.body,
  }) {
    if (!canSelectCard(job, card)) return false;

    final member = party[job]!;
    member.currentAp -= card.cost;
    member.selectedActions.add(
      SelectedCardAction(job: job, card: card, targetPart: targetPart),
    );
    return true;
  }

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

  void clearSelection(JobClass job) {
    final member = party[job];
    if (member == null) return;
    for (final action in member.selectedActions) {
      member.currentAp += action.card.cost;
    }
    member.selectedActions.clear();
  }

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

  void autoSelectAllAI({JobClass? playerJob}) {
    for (final job in JobClass.values) {
      if (job != playerJob) {
        autoSelectForJob(job);
      }
    }
  }

  void _autoSelectBard(PartyMemberState member) {
    final hasLowHpAlly = party.values.any((m) => m.isAlive && m.hpRatio <= 0.70);

    final availableCards = List<CardModel>.from(member.hand);

    if (hasLowHpAlly) {
      availableCards.sort((a, b) {
        if (a.isHealCard && !b.isHealCard) return -1;
        if (!a.isHealCard && b.isHealCard) return 1;
        return b.value.compareTo(a.value);
      });
    } else {
      availableCards.sort((a, b) => b.value.compareTo(a.value));
    }

    _pickCardsWithinAp(member, availableCards, _pickBestTarget(CardAttribute.wind));
  }

  void _autoSelectWealthy(PartyMemberState member) {
    final hasLowHandAlly = party.values.any(
      (m) => m.isAlive && m.hand.length <= 3,
    );

    final availableCards = List<CardModel>.from(member.hand);

    if (hasLowHandAlly) {
      availableCards.sort((a, b) {
        if (a.drawBonus > 0 && b.drawBonus == 0) return -1;
        if (a.drawBonus == 0 && b.drawBonus > 0) return 1;
        if (a.drawBonus != b.drawBonus) return b.drawBonus.compareTo(a.drawBonus);
        if (a.isDefenseCard && !b.isDefenseCard) return -1;
        if (!a.isDefenseCard && b.isDefenseCard) return 1;
        return b.value.compareTo(a.value);
      });
    } else {
      availableCards.sort((a, b) {
        if (a.isDefenseCard && !b.isDefenseCard) return -1;
        if (!a.isDefenseCard && b.isDefenseCard) return 1;
        return b.value.compareTo(a.value);
      });
    }

    _pickCardsWithinAp(member, availableCards, _pickBestTarget(CardAttribute.fire));
  }

  void _autoSelectThief(PartyMemberState member) {
    final availableCards = List<CardModel>.from(member.hand)
      ..sort((a, b) {
        final scoreA = (a.cost * 10000) + a.value;
        final scoreB = (b.cost * 10000) + b.value;
        return scoreB.compareTo(scoreA);
      });

    final target = (!boss.isSinglePart && !boss.isWeaponDestroyed)
        ? BossPartType.weapon
        : BossPartType.body;
    _pickCardsWithinAp(member, availableCards, target);
  }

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

  BossPartType _pickBestTarget(CardAttribute attackerAttr) {
    if (boss.isSinglePart) return BossPartType.body;
    if (!boss.isWeaponDestroyed) return BossPartType.weapon;
    if (!boss.isShieldDestroyed) return BossPartType.shield;
    return BossPartType.body;
  }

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

  CombatTurnReport resolveTurn() {
    if (combatStatus != CombatStatus.inProgress) {
      throw StateError('전투가 이미 종료된 상태입니다 ($combatStatus).');
    }

    final logs = <String>[];
    final partDestroyedEvents = <String>[];
    final actionResults = <CardActionResult>[];

    logs.add('=== 제 $turnNumber 턴 전투 정산 시작 ===');

    final chainCounts = {
      CardAttribute.fire: 0,
      CardAttribute.wind: 0,
      CardAttribute.water: 0,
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
      '물(${chainCounts[CardAttribute.water]})',
    );

    int totalPartyDefense = persistentPartyDefense;
    if (totalPartyDefense > 0) {
      logs.add('지속 방어막 유지: +$totalPartyDefense DEF 적용');
    }
    int totalDamageDealt = 0;
    int totalHealingDone = 0;
    int thiefDebuffReduction = 0;

    final executionOrder = [
      JobClass.wealthy,
      JobClass.bard,
      JobClass.thief,
      JobClass.mercenary,
    ];

    for (final job in executionOrder) {
      final member = party[job]!;
      if (member.isDead) continue;

      for (final action in member.selectedActions) {
        final card = action.card;
        final spec = card.skillSpec;
        final chain = chainCounts[card.attribute] ?? 1;
        final chainMult = getChainMultiplier(chain);
        final chainBonusMult =
            (spec.chainBonusThreshold > 0 && chain >= spec.chainBonusThreshold)
                ? 1.20
                : 1.0;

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
          final defValue = (card.value * chainMult * chainBonusMult).round();
          totalPartyDefense += defValue;

          if (spec.isMultiTurnDefense) {
            final carryDef = (defValue * 0.5).round();
            partyBuffs.add(
              ActiveBuff(
                label: '지속방어 +$carryDef',
                type: BuffType.defenseUp,
                value: carryDef.toDouble(),
                remainingTurns: 2,
              ),
            );
            appliedEffects.add('2T방어');
          }

          final effectNote =
              appliedEffects.isEmpty ? '' : ' [${appliedEffects.join(', ')}]';
          final result = CardActionResult(
            job: job,
            card: card,
            targetPart: targetType,
            chainCount: chain,
            chainMultiplier: chainMult,
            attrMultiplier: 1.0,
            rawValue: card.value,
            effectiveValue: defValue,
            appliedEffects: appliedEffects,
            description:
                '${job.label}의 방어막 전개: +$defValue 방어력 획득 ($chain체인)$effectNote',
          );
          actionResults.add(result);
          logs.add(result.description);
        } else if (card.isHealCard) {
          final healValue = (card.value * chainMult * chainBonusMult).round();
          int healedInThisCard = 0;
          for (final ally in party.values) {
            if (ally.isAlive) {
              healedInThisCard += ally.heal(healValue);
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

          final effectNote =
              appliedEffects.isEmpty ? '' : ' [${appliedEffects.join(', ')}]';
          final result = CardActionResult(
            job: job,
            card: card,
            targetPart: targetType,
            chainCount: chain,
            chainMultiplier: chainMult,
            attrMultiplier: 1.0,
            rawValue: card.value,
            effectiveValue: healValue,
            appliedEffects: appliedEffects,
            description:
                '${job.label}의 전체 치유: 아군 전원 $healValue 회복 ($chain체인)$effectNote',
          );
          actionResults.add(result);
          logs.add(result.description);
        } else {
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

          if (spec.isAoe) {
            appliedEffects.add('AOE');
            final targets = List<BossPartModel>.from(boss.activeParts);
            for (final part in targets) {
              final partAttrMult =
                  getAttributeMultiplier(card.attribute, part.attribute);
              double dmg = card.value *
                  (1.0 + partyAttackBonusRate) *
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
                (1.0 + partyAttackBonusRate) *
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
            thiefDebuffReduction += debuffAmt;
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

        _checkPartDestruction(logs, partDestroyedEvents);

        if (boss.isDefeated) {
          combatStatus = CombatStatus.victory;
          logs.add('★ 보스의 본체가 파괴되었습니다! 아군 파티의 승리! ★');
          break;
        }
      }

      if (boss.isDefeated) break;
    }

    final pattern = boss.getPatternForTurn(turnNumber);
    int bossRawAttack = 0;
    int actualBossDamage = 0;
    final bossDamagesByJob = <JobClass, int>{};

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

      final int effectiveBossAttack = max(0, bossRawAttack - thiefDebuffReduction);

      actualBossDamage = max(0, effectiveBossAttack - totalPartyDefense);

      if (pattern.isAoe) {
        logs.add(
          '보스 패턴 [${pattern.name} (${pattern.attackKind.label})]: '
          '기본 $bossRawAttack -> 디버프(-$thiefDebuffReduction) -> 방어막(-$totalPartyDefense) = '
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
            '(디버프 -$thiefDebuffReduction, 방어 -$totalPartyDefense)',
          );
          if (targetMember.isDead) {
            logs.add('☠ ${targetMember.job.label}이(가) 보스의 공격에 쓰러졌습니다!');
          }
        }
      }

      if (party.values.every((m) => m.isDead)) {
        combatStatus = CombatStatus.defeat;
        logs.add('파티 전원이 쓰러졌습니다... 패배!');
      }
    }

    final currentTurn = turnNumber;
    final prevEnrage = boss.enrageStack;

    if (boss.enrageStack > 0) {
      logs.add('보스 현재 광폭화 상태: ${boss.enrageStack}단계 (공격력 +${boss.enrageStack * 20}% 적용 중)');
    }

    _prepareNextTurn(turnDrawBonusTotal, logs);

    return CombatTurnReport(
      turnNumber: currentTurn,
      status: combatStatus,
      chainCounts: chainCounts,
      actions: actionResults,
      partDestroyedEvents: partDestroyedEvents,
      totalDamageDealt: totalDamageDealt,
      totalHealingDone: totalHealingDone,
      partyDefenseBuff: totalPartyDefense,
      bossRawAttack: bossRawAttack,
      bossActualDamage: actualBossDamage,
      bossPatternName: pattern.name,
      bossAttackKind: pattern.attackKind,
      isBossAoe: pattern.isAoe,
      bossDamagesByJob: bossDamagesByJob,
      previousEnrageStack: prevEnrage,
      newEnrageStack: boss.enrageStack,
      turnDrawBonus: turnDrawBonusTotal,
      logs: logs,
    );
  }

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

  void _prepareNextTurn(int previousTurnDrawBonus, [List<String>? logs]) {
    for (final member in party.values) {
      for (final action in member.selectedActions) {
        member.hand.removeWhere((c) => c.id == action.card.id);
        member.discardPile.add(action.card);
      }
      member.selectedActions.clear();
    }

    if (combatStatus == CombatStatus.inProgress) {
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

      final drawCount = 1 + previousTurnDrawBonus;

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
