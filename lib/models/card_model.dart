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

  // 직업별 역할 구분 헬퍼 getter
  bool get isMercenary => this == JobClass.mercenary;
  bool get isWealthy => this == JobClass.wealthy;
  bool get isThief => this == JobClass.thief;
  bool get isBard => this == JobClass.bard;

  // 역할 특성 getter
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
  final int value; // 공격력 / 방어력 / 힐량 수치
  final int drawBonus; // 추가 드로우 수치 (기본값 0)
  final String rarity; // 카드 레어도 (SR, UR, MR)
  final String? skillName; // 원문 각성 스킬명
  final String effect; // 카드 상세 효과
  final String? fullTitle; // 원본 타이틀명
  final String? imageAsset; // 선택적 개별 카드 이미지 경로
  final bool isCommon; // 전 직업 공용 카드 여부

  /// 최대 덱 편성 코스트 (10장 덱 기준 50 CP)
  static const int maxDeckCost = 50;

  /// 등급별 덱 편성 코스트 (MR 8, UR 5, SR 2)
  int get deckCost {
    switch (rarity) {
      case 'MR':
        return 8;
      case 'UR':
        return 5;
      case 'SR':
      default:
        return 2;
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
    this.rarity = 'SR',
    this.skillName,
    this.effect = '',
    this.fullTitle,
    this.imageAsset,
    this.isCommon = false,
  });

  // JSON 맵핑 팩토리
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
      rarity: json['rarity'] as String? ?? 'SR',
      skillName: json['skill_name'] as String?,
      effect: json['effect'] as String? ?? '',
      fullTitle: json['full_name'] as String?,
      imageAsset: json['image'] as String?,
      isCommon: cardIsCommon,
    );
  }

  // Helper to map job string to enum.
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
        return JobClass.mercenary; // default for common
      default:
        return JobClass.mercenary;
    }
  }

  // ---- Instance getters ----------------------------------------------------
  bool get isMercenaryCard => job == JobClass.mercenary || isCommon;
  bool get isWealthyCard   => job == JobClass.wealthy   || isCommon;
  bool get isThiefCard     => job == JobClass.thief     || isCommon;
  bool get isBardCard      => job == JobClass.bard      || isCommon;

  bool get isAttackCard => job == JobClass.mercenary && !isCommon && !isSelfBuffCard;
  bool get isDefenseCard => job == JobClass.wealthy && !isCommon;
  bool get isDebuffCard => job == JobClass.thief || isCommon;
  bool get isHealCard   => job == JobClass.bard && !isCommon;
  bool get hasDrawBonus => drawBonus > 0;

  /// 용병 등 공격 직업 카드 중 원문 스킬이 순수 자기/아군 버프인 카드 여부
  bool get isSelfBuffCard {
    if (job != JobClass.mercenary || isCommon) return false;
    final hasEnemyTarget =
        effect.contains('적 개체') || effect.contains('적 전체');
    if (hasEnemyTarget) return false;
    return effect.startsWith('자신') &&
        (effect.contains('상승') || effect.contains('업'));
  }

  /// 아군 대상 선택이 필요한 카드 여부 (버프·방어·힐)
  bool get isAllyTargetCard => isDefenseCard || isHealCard || isSelfBuffCard;

  /// 적(보스) 대상 선택이 필요한 카드 여부 (공격·디버프)
  bool get isEnemyTargetCard => isAttackCard || isDebuffCard;

  /// 레어도 오름차순 정렬용 가중치 (SR: 0 < UR: 1 < MR: 2)
  int get rarityOrder {
    switch (rarity) {
      case 'SR':
        return 0;
      case 'UR':
        return 1;
      case 'MR':
        return 2;
      default:
        return 0;
    }
  }

  /// 카드의 파싱된 스킬 효과 명세
  CardSkillSpec get skillSpec => CardSkillSpec.fromCard(this);

  /// Leader 카드 1.5배 보너스 적용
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
      skillName: skillName,
      effect: effect,
      fullTitle: fullTitle,
      imageAsset: imageAsset,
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
    String? skillName,
    String? effect,
    String? fullTitle,
    String? imageAsset,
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
      skillName: skillName ?? this.skillName,
      effect: effect ?? this.effect,
      fullTitle: fullTitle ?? this.fullTitle,
      imageAsset: imageAsset ?? this.imageAsset,
      isCommon: isCommon ?? this.isCommon,
    );
  }

  @override
  String toString() =>
      '$name [레어도:$rarity, 코스트:$cost, 속성:${attribute.label}, 직업:${job.label}, 수치:$value, 드로우+$drawBonus, 공용:$isCommon]';

  // ---- Static helpers ------------------------------------------------------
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

  /// 보스 약점 속성 우선순위를 반영한 카드 평가 점수 산출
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

    // 방어/힐 카드는 아군 약점 속성 체인 시너지 가중치 적용
    if (card.attribute == primary) {
      return (card.value * 1.35).round();
    }
    if (secondary != null && card.attribute == secondary) {
      return (card.value * 1.15).round();
    }
    return card.value;
  }

  /// 덱 편성 코스트(최대 50 CP)와 10장을 충족하는 추천 덱 자동 구성 (MR/UR/SR 최적 조합)
  static List<CardModel> buildRecommendedDeck(
    List<CardModel> pool, {
    List<CardAttribute>? preferredAttributes,
  }) {
    int compareByScore(CardModel a, CardModel b) =>
        _recommendedCardScore(b, preferredAttributes)
            .compareTo(_recommendedCardScore(a, preferredAttributes));

    final mrs = pool.where((c) => c.rarity == 'MR').toList()
      ..sort(compareByScore);
    final urs = pool.where((c) => c.rarity == 'UR').toList()
      ..sort(compareByScore);
    final srs = pool.where((c) => c.rarity != 'MR' && c.rarity != 'UR').toList()
      ..sort(compareByScore);

    // 등급별 상위 후보를 모아 0/1 배낭 DP로 10장 · 50 CP 이내 최고 점수 덱 산출
    final candidatesPool = <CardModel>[
      ...mrs.take(20),
      ...urs.take(20),
      ...srs.take(20),
    ];

    const targetCount = 10;
    var dp = <int, _RecommendedDeckState>{
      0: const _RecommendedDeckState(0, []),
    };

    for (final card in candidatesPool) {
      final cCost = card.deckCost;
      final cVal = _recommendedCardScore(card, preferredAttributes);
      final nextDp = Map<int, _RecommendedDeckState>.from(dp);
      for (final entry in dp.entries) {
        final cnt = entry.key ~/ 100;
        final cost = entry.key % 100;
        if (cnt < targetCount && cost + cCost <= maxDeckCost) {
          final nextKey = (cnt + 1) * 100 + (cost + cCost);
          final nextVal = entry.value.value + cVal;
          if (!nextDp.containsKey(nextKey) ||
              nextDp[nextKey]!.value < nextVal) {
            nextDp[nextKey] = _RecommendedDeckState(
              nextVal,
              [...entry.value.cards, card],
            );
          }
        }
      }
      dp = nextDp;
    }

    final validDecks =
        dp.entries.where((e) => (e.key ~/ 100) == targetCount).toList();
    List<CardModel> result;
    if (validDecks.isNotEmpty) {
      validDecks.sort((a, b) => b.value.value.compareTo(a.value.value));
      result = List<CardModel>.from(validDecks.first.value.cards);
    } else {
      result = pool.take(targetCount).toList();
    }

    if (preferredAttributes != null && preferredAttributes.isNotEmpty) {
      result.sort(compareByScore);
      // 리더(0번 슬롯)는 보스 최우선 약점 속성 카드로 자동 배치
      final primaryAttr = preferredAttributes.first;
      final primaryIdx =
          result.indexWhere((c) => c.attribute == primaryAttr);
      if (primaryIdx > 0) {
        final leader = result.removeAt(primaryIdx);
        result.insert(0, leader);
      }
    }
    return result;
  }
}

class _RecommendedDeckState {
  final int value;
  final List<CardModel> cards;
  const _RecommendedDeckState(this.value, this.cards);
}
