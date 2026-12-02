import 'package:flutter/material.dart';

import 'card_repository.dart';
import 'card_skill_spec.dart';

enum JobClass {
  mercenary('용병', '딜러', Colors.red),
  wealthy('부호', '탱커/버퍼', Colors.blue),
  thief('도적', '디버퍼/딜러', Colors.purple),
  bard('가희', '힐러', Colors.green);

  final String label;
  final String role;
  final Color color;

  const JobClass(this.label, this.role, this.color);

  bool get isMercenary => this == JobClass.mercenary;
  bool get isWealthy => this == JobClass.wealthy;
  bool get isThief => this == JobClass.thief;
  bool get isBard => this == JobClass.bard;

  bool get isAttacker => this == JobClass.mercenary;
  bool get isDefender => this == JobClass.wealthy;
  bool get isDebuffer => this == JobClass.thief;
  bool get isHealer => this == JobClass.bard;
}

enum CardAttribute {
  fire('불'),
  wind('바람'),
  water('물');

  final String label;
  const CardAttribute(this.label);
}

class CardModel {
  final String id;
  final String name;
  final int cost;
  final CardAttribute attribute;
  final JobClass job;
  final int value;
  final int drawBonus;
  final String rarity;
  final String effect;
  final String? fullTitle;
  final bool isCommon;

  static const int maxDeckCost = 35;

  int get deckCost {
    switch (rarity) {
      case 'UR':
        return 10;
      case 'SR':
        return 3;
      case 'R':
        return 2;
      case '☆2':
        return 1;
      default:
        return 1;
    }
  }

  const CardModel({
    required this.id,
    required this.name,
    required this.cost,
    required this.attribute,
    required this.job,
    required this.value,
    this.drawBonus = 0,
    this.rarity = 'R',
    this.effect = '',
    this.fullTitle,
    this.isCommon = false,
  });

  factory CardModel.fromJson(Map<String, dynamic> json, {JobClass? job, bool isCommon = false}) {
    final JobClass resolvedJob = job ?? _jobFromString(json['job'] as String? ?? 'mercenary');
    final attrStr = json['attribute'] as String? ?? '화';
    CardAttribute attr;
    if (attrStr.contains('풍') || attrStr.contains('바람')) {
      attr = CardAttribute.wind;
    } else if (attrStr.contains('빙') || attrStr.contains('수') || attrStr.contains('물') || attrStr.contains('암')) {
      attr = CardAttribute.water;
    } else {
      attr = CardAttribute.fire;
    }

    final cardIsCommon = isCommon || (json['isCommon'] == true) || (json['job'] == 'common');

    return CardModel(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      cost: (json['cost'] as num?)?.toInt() ?? 3,
      attribute: attr,
      job: resolvedJob,
      value: (json['value'] as num?)?.toInt() ?? 5000,
      drawBonus: (json['drawBonus'] as num?)?.toInt() ?? 0,
      rarity: json['rarity'] as String? ?? 'R',
      effect: json['effect'] as String? ?? '',
      fullTitle: json['full_name'] as String?,
      isCommon: cardIsCommon,
    );
  }

  static JobClass _jobFromString(String jobStr) {
    switch (jobStr) {
      case 'mercenary':
        return JobClass.mercenary;
      case 'wealthy':
        return JobClass.wealthy;
      case 'thief':
        return JobClass.thief;
      case 'bard':
        return JobClass.bard;
      case 'common':
        return JobClass.mercenary;
      default:
        return JobClass.mercenary;
    }
  }

  bool get isMercenaryCard => job == JobClass.mercenary || isCommon;
  bool get isWealthyCard   => job == JobClass.wealthy   || isCommon;
  bool get isThiefCard     => job == JobClass.thief     || isCommon;
  bool get isBardCard      => job == JobClass.bard      || isCommon;

  bool get isAttackCard => job == JobClass.mercenary && !isCommon;
  bool get isDefenseCard => job == JobClass.wealthy && !isCommon;
  bool get isDebuffCard => job == JobClass.thief || isCommon;
  bool get isHealCard   => job == JobClass.bard && !isCommon;
  bool get hasDrawBonus => drawBonus > 0;

  CardSkillSpec get skillSpec => CardSkillSpec.fromCard(this);

  CardModel applyLeaderBonus() {
    return CardModel(
      id: id,
      name: name,
      cost: cost,
      attribute: attribute,
      job: job,
      value: (value * 1.5).round(),
      drawBonus: drawBonus,
      rarity: rarity,
      effect: effect,
      fullTitle: fullTitle,
      isCommon: isCommon,
    );
  }

  CardModel copyWith({
    String? id,
    String? name,
    int? cost,
    CardAttribute? attribute,
    JobClass? job,
    int? value,
    int? drawBonus,
    String? rarity,
    String? effect,
    String? fullTitle,
    bool? isCommon,
  }) {
    return CardModel(
      id: id ?? this.id,
      name: name ?? this.name,
      cost: cost ?? this.cost,
      attribute: attribute ?? this.attribute,
      job: job ?? this.job,
      value: value ?? this.value,
      drawBonus: drawBonus ?? this.drawBonus,
      rarity: rarity ?? this.rarity,
      effect: effect ?? this.effect,
      fullTitle: fullTitle ?? this.fullTitle,
      isCommon: isCommon ?? this.isCommon,
    );
  }

  @override
  String toString() =>
      '$name [레어도:$rarity, 코스트:$cost, 속성:${attribute.label}, 직업:${job.label}, 수치:$value, 드로우+$drawBonus, 공용:$isCommon]';

  static List<CardModel> getCardPoolByJob(JobClass job) {
    final repo = CardRepository();
    final all = repo.allCards;
    return all.where((c) => c.job == job || c.isCommon).toList();
  }

  static CardAttribute _resistedByPrimaryWeakness(CardAttribute primary) {
    switch (primary) {
      case CardAttribute.fire:
        return CardAttribute.water;
      case CardAttribute.water:
        return CardAttribute.wind;
      case CardAttribute.wind:
        return CardAttribute.fire;
    }
  }

  static int _recommendedCardScore(
    CardModel card,
    List<CardAttribute>? preferredAttributes,
  ) {
    if (preferredAttributes == null || preferredAttributes.isEmpty) {
      return card.value;
    }
    final primary = preferredAttributes.first;
    final secondary =
        preferredAttributes.length > 1 ? preferredAttributes[1] : null;
    final resisted = _resistedByPrimaryWeakness(primary);

    if (card.isAttackCard || card.isDebuffCard) {
      if (card.attribute == primary) {
        return (card.value * 1.90).round();
      }
      if (secondary != null && card.attribute == secondary) {
        return (card.value * 1.50).round();
      }
      if (card.attribute == resisted) {
        return (card.value * 0.65).round();
      }
      return card.value;
    }

    if (card.attribute == primary) {
      return (card.value * 1.35).round();
    }
    if (secondary != null && card.attribute == secondary) {
      return (card.value * 1.15).round();
    }
    return card.value;
  }

  static List<CardModel> buildRecommendedDeck(
    List<CardModel> pool, {
    List<CardAttribute>? preferredAttributes,
  }) {
    final urs = pool.where((c) => c.rarity == 'UR').toList()
      ..sort(
        (a, b) => _recommendedCardScore(b, preferredAttributes)
            .compareTo(_recommendedCardScore(a, preferredAttributes)),
      );
    final nonUrs = pool.where((c) => c.rarity != 'UR').toList()
      ..sort(
        (a, b) => _recommendedCardScore(b, preferredAttributes)
            .compareTo(_recommendedCardScore(a, preferredAttributes)),
      );

    List<CardModel>? bestDeck;
    int bestScore = -1;

    for (final urCount in [2, 1, 0]) {
      if (urs.length < urCount) continue;
      final selectedUr = urs.take(urCount).toList();
      final remCards = 10 - urCount;
      final urCost = selectedUr.fold(0, (sum, c) => sum + c.deckCost);
      final remCost = maxDeckCost - urCost;

      var dp = <int, _RecommendedDeckState>{
        0: const _RecommendedDeckState(0, []),
      };

      for (final card in nonUrs) {
        final cCost = card.deckCost;
        final cVal = _recommendedCardScore(card, preferredAttributes);
        final nextDp = Map<int, _RecommendedDeckState>.from(dp);
        for (final entry in dp.entries) {
          final cnt = entry.key ~/ 100;
          final cost = entry.key % 100;
          if (cnt < remCards && cost + cCost <= remCost) {
            final nextKey = (cnt + 1) * 100 + (cost + cCost);
            final nextVal = entry.value.value + cVal;
            if (!nextDp.containsKey(nextKey) || nextDp[nextKey]!.value < nextVal) {
              nextDp[nextKey] = _RecommendedDeckState(nextVal, [...entry.value.cards, card]);
            }
          }
        }
        dp = nextDp;
      }

      final candidates = dp.entries.where((e) => (e.key ~/ 100) == remCards).toList();
      if (candidates.isNotEmpty) {
        candidates.sort((a, b) => b.value.value.compareTo(a.value.value));
        final bestCandidate = candidates.first;
        final totalScore = bestCandidate.value.value +
            selectedUr.fold<int>(
              0,
              (sum, c) => sum + _recommendedCardScore(c, preferredAttributes),
            );
        if (totalScore > bestScore) {
          bestScore = totalScore;
          bestDeck = [...selectedUr, ...bestCandidate.value.cards];
        }
      }
    }

    final result = bestDeck ?? pool.take(10).toList();
    if (preferredAttributes != null && preferredAttributes.isNotEmpty) {
      result.sort(
        (a, b) => _recommendedCardScore(b, preferredAttributes)
            .compareTo(_recommendedCardScore(a, preferredAttributes)),
      );
    }
    return result;
  }
}

class _RecommendedDeckState {
  final int value;
  final List<CardModel> cards;
  const _RecommendedDeckState(this.value, this.cards);
}
