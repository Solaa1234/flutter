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
  water('물'),
  light('빛'),
  dark('어둠');

  final String label;
  const CardAttribute(this.label);
}

/// 추천 덱 자동 편성 전략
enum RecommendedDeckStrategy {
  /// 신규 방식: 고레어도(UR/MR) 직업 특성 최우선 + 후반 한방 빌드업(버프/디버프) 혼합
  balancedBuildup(
    '직업·빌드업',
    '고레어도(UR/MR) 직업 특성 우선 + 후반 한방 빌드업(버프·디버프) 2장 혼합',
  ),

  /// 기존 방식: 보스 약점 속성과 순수 수치(value) 총합 극대화
  weaknessPower(
    '약점·화력(기존)',
    '기존 방식 · 보스 약점 속성과 순수 수치(value) 총합 극대화',
  );

  final String label;
  final String description;
  const RecommendedDeckStrategy(this.label, this.description);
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
    } else if (attrStr.contains('광') || attrStr.contains('빛')) {
      attr = CardAttribute.light;
    } else if (attrStr.contains('암') || attrStr.contains('어둠')) {
      attr = CardAttribute.dark;
    } else if (attrStr.contains('빙') || attrStr.contains('수') || attrStr.contains('물')) {
      attr = CardAttribute.water;
    } else {
      attr = CardAttribute.fire;
    }

    final cardIsCommon = isCommon || (json['isCommon'] == true) || (json['job'] == 'common');

    final effectText = json['effect'] as String? ?? '';
    int parsedDrawBonus = (json['drawBonus'] as num?)?.toInt() ?? 0;
    if (parsedDrawBonus <= 0 && effectText.isNotEmpty) {
      final drawMatch = RegExp(r'드로\s*\+\s*([1-9]|[１-９])').firstMatch(effectText);
      if (drawMatch != null) {
        final rawDigit = drawMatch.group(1)!;
        final normalized = rawDigit.codeUnitAt(0) >= 0xFF10 &&
                rawDigit.codeUnitAt(0) <= 0xFF19
            ? String.fromCharCode(rawDigit.codeUnitAt(0) - 0xFF10 + 0x30)
            : rawDigit;
        parsedDrawBonus = int.tryParse(normalized) ?? 0;
      }
    }

    return CardModel(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      cost: (json['cost'] as num?)?.toInt() ?? 3,
      attribute: attr,
      job: resolvedJob,
      value: (json['value'] as num?)?.toInt() ?? 5000,
      drawBonus: parsedDrawBonus,
      rarity: json['rarity'] as String? ?? 'SR',
      skillName: json['skill_name'] as String?,
      effect: effectText,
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

  /// 아군 전체 대상 카드 여부 (`아군 전원`/`아군 전체` 등 전체 범위, `아군 1명`/`자신` 단일 제외)
  bool get isAllAllyTargetCard {
    if (!isAllyTargetCard) return false;
    if (effect.contains('아군 1명') ||
        effect.contains('아군 개체') ||
        (effect.startsWith('자신') && !effect.contains('아군 전원') && !effect.contains('아군 전체'))) {
      return false;
    }
    return effect.contains('아군 전원') ||
        effect.contains('아군 전체') ||
        isDefenseCard ||
        isHealCard;
  }

  /// 적(보스) 대상 선택이 필요한 카드 여부 (공격·디버프)
  bool get isEnemyTargetCard => isAttackCard || isDebuffCard;

  /// 적 전체(AOE) 대상 카드 여부
  bool get isAllEnemyTargetCard => isEnemyTargetCard && skillSpec.isAoe;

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

  static CardAttribute? _resistedByPrimaryWeakness(CardAttribute primary) {
    switch (primary) {
      case CardAttribute.fire:
        return CardAttribute.water;
      case CardAttribute.water:
        return CardAttribute.wind;
      case CardAttribute.wind:
        return CardAttribute.fire;
      case CardAttribute.light:
      case CardAttribute.dark:
        return null; // 빛·어둠은 상호 약점이므로 역상성 반감 없음
    }
  }

  /// 직업 특성에 가장 어울리는 핵심 카드 여부
  ///
  /// - 용병/도적: 데미지 카드
  /// - 부호: 방어/디버프/버프 카드
  /// - 가희: 힐/버프/디버프 카드
  static bool isJobSignatureCard(CardModel card, JobClass job) {
    final spec = card.skillSpec;
    switch (job) {
      case JobClass.mercenary:
        return card.isAttackCard;
      case JobClass.thief:
        return !card.isCommon &&
            card.job == JobClass.thief &&
            (card.effect.contains('대미지') ||
                card.effect.contains('데미지') ||
                card.effect.contains('공격'));
      case JobClass.wealthy:
        return card.isDefenseCard ||
            card.isDebuffCard ||
            spec.attackBuffPercent > 0 ||
            card.hasDrawBonus;
      case JobClass.bard:
        return card.isHealCard ||
            spec.attackBuffPercent > 0 ||
            spec.critChanceBonus > 0 ||
            card.isDebuffCard;
    }
  }

  /// 후반 한방(폭딜)을 위한 직업별 빌드업(버프·디버프·드로우) 카드 여부
  static bool isBuildupCard(CardModel card, JobClass job) {
    final spec = card.skillSpec;
    switch (job) {
      case JobClass.mercenary:
        return card.isSelfBuffCard ||
            spec.attackBuffPercent > 0 ||
            spec.critChanceBonus > 0;
      case JobClass.thief:
        return spec.defenseDownRate > 0 ||
            spec.attackBuffPercent > 0 ||
            spec.critChanceBonus > 0 ||
            card.effect.contains('감소') ||
            card.effect.contains('하락');
      case JobClass.wealthy:
        return card.hasDrawBonus ||
            spec.isMultiTurnDefense ||
            spec.attackBuffPercent > 0 ||
            spec.critChanceBonus > 0;
      case JobClass.bard:
        return spec.attackBuffPercent > 0 ||
            spec.critChanceBonus > 0 ||
            card.isDebuffCard;
    }
  }

  /// 보스 약점 속성 · 고레어도(UR/MR) 직업 특성 · 빌드업 저코스트 가산점을 반영한 카드 점수 산출
  static int _recommendedCardScore(
    CardModel card,
    List<CardAttribute>? preferredAttributes, {
    JobClass? targetJob,
    bool preferLowCostBuildup = false,
  }) {
    double score = card.value.toDouble();

    if (preferredAttributes != null && preferredAttributes.isNotEmpty) {
      final primary = preferredAttributes.first;
      final secondary =
          preferredAttributes.length > 1 ? preferredAttributes[1] : null;
      final resisted = _resistedByPrimaryWeakness(primary);

      if (card.isAttackCard || card.isDebuffCard) {
        if (card.attribute == primary) {
          score *= 1.90;
        } else if (secondary != null && card.attribute == secondary) {
          score *= 1.50;
        } else if (resisted != null && card.attribute == resisted) {
          score *= 0.65;
        }
      } else {
        // 방어/힐/버프 카드는 아군 약점 속성 체인 시너지 가중치 적용
        if (card.attribute == primary) {
          score *= 1.35;
        } else if (secondary != null && card.attribute == secondary) {
          score *= 1.15;
        }
      }
    }

    // 고레어도(MR/UR) 카드는 직업 특성에 가장 어울리는 카드를 최우선 선택
    final isHighRarity = card.rarity == 'MR' || card.rarity == 'UR';
    if (targetJob != null && isHighRarity) {
      if (isJobSignatureCard(card, targetJob)) {
        score *= 1.25;
      } else {
        score *= 0.82;
      }
    }

    // 빌드업(버프/디버프/드로우) 카드 저코스트 가산점 (초반 패 순환 + 후반 한방 콤보)
    if (preferLowCostBuildup ||
        (targetJob != null && isBuildupCard(card, targetJob))) {
      if (card.cost <= 2) {
        score *= 1.20;
      } else if (card.cost == 3) {
        score *= 1.10;
      }
    }

    return score.round();
  }

  /// 덱 편성 코스트(최대 50 CP)와 10장을 충족하는 추천 덱 자동 구성
  ///
  /// - [RecommendedDeckStrategy.balancedBuildup]: 직업별 빌드업 2장 + 고레어도 직업 특성 우선 DP
  /// - [RecommendedDeckStrategy.weaknessPower]: 기존 약점 속성 × 순수 수치 총합 극대화 DP
  static List<CardModel> buildRecommendedDeck(
    List<CardModel> pool, {
    List<CardAttribute>? preferredAttributes,
    JobClass? targetJob,
    RecommendedDeckStrategy strategy = RecommendedDeckStrategy.balancedBuildup,
  }) {
    if (pool.isEmpty) return [];

    if (strategy == RecommendedDeckStrategy.weaknessPower) {
      return _buildClassicWeaknessDeck(
        pool,
        preferredAttributes: preferredAttributes,
      );
    }

    final resolvedJob = targetJob ??
        pool
            .firstWhere(
              (c) => !c.isCommon,
              orElse: () => pool.first,
            )
            .job;

    int compareByScore(CardModel a, CardModel b) => _recommendedCardScore(
          b,
          preferredAttributes,
          targetJob: resolvedJob,
        ).compareTo(
          _recommendedCardScore(
            a,
            preferredAttributes,
            targetJob: resolvedJob,
          ),
        );

    int compareBuildup(CardModel a, CardModel b) => _recommendedCardScore(
          b,
          preferredAttributes,
          targetJob: resolvedJob,
          preferLowCostBuildup: true,
        ).compareTo(
          _recommendedCardScore(
            a,
            preferredAttributes,
            targetJob: resolvedJob,
            preferLowCostBuildup: true,
          ),
        );

    const targetCount = 10;
    const buildupQuota = 2;
    const maxBuildupBudget = 12;

    // 1단계: 후반 한방 빌드업(버프·디버프·드로우) 2장 선선발 (최대 12 CP 한도)
    final buildupCandidates = pool
        .where((c) => isBuildupCard(c, resolvedJob))
        .toList()
      ..sort(compareBuildup);

    final seeded = <CardModel>[];
    final seededIds = <String>{};
    int seededCost = 0;

    for (final card in buildupCandidates) {
      if (seeded.length >= buildupQuota) break;
      if (seededIds.contains(card.id)) continue;
      if (seededCost + card.deckCost <= maxBuildupBudget) {
        seeded.add(card);
        seededIds.add(card.id);
        seededCost += card.deckCost;
      }
    }

    // 2단계: 남은 슬롯과 남은 CP 예산으로 고레어도 직업 특성 + 약점 메인 카드 DP 최적화
    final remainingPool =
        pool.where((c) => !seededIds.contains(c.id)).toList();
    final remainingCount = targetCount - seeded.length;
    final remainingBudget = maxDeckCost - seededCost;

    final mrs = remainingPool.where((c) => c.rarity == 'MR').toList()
      ..sort(compareByScore);
    final urs = remainingPool.where((c) => c.rarity == 'UR').toList()
      ..sort(compareByScore);
    final srs = remainingPool
        .where((c) => c.rarity != 'MR' && c.rarity != 'UR')
        .toList()
      ..sort(compareByScore);

    final candidatesPool = <CardModel>[
      ...mrs.take(24),
      ...urs.take(24),
      ...srs.take(20),
    ];

    var dp = <int, _RecommendedDeckState>{
      0: const _RecommendedDeckState(0, []),
    };

    for (final card in candidatesPool) {
      final cCost = card.deckCost;
      final cVal = _recommendedCardScore(
        card,
        preferredAttributes,
        targetJob: resolvedJob,
      );
      final nextDp = Map<int, _RecommendedDeckState>.from(dp);
      for (final entry in dp.entries) {
        final cnt = entry.key ~/ 100;
        final cost = entry.key % 100;
        if (cnt < remainingCount && cost + cCost <= remainingBudget) {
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
        dp.entries.where((e) => (e.key ~/ 100) == remainingCount).toList();
    List<CardModel> result;
    if (validDecks.isNotEmpty) {
      validDecks.sort((a, b) => b.value.value.compareTo(a.value.value));
      result = [...seeded, ...validDecks.first.value.cards];
    } else {
      result = pool.take(targetCount).toList();
    }

    result.sort(compareByScore);
    if (preferredAttributes != null && preferredAttributes.isNotEmpty) {
      // 리더(0번 슬롯)는 보스 최우선 약점 속성 + 직업 특성 카드로 우선 배치
      final primaryAttr = preferredAttributes.first;
      int primaryIdx = result.indexWhere(
        (c) => c.attribute == primaryAttr && isJobSignatureCard(c, resolvedJob),
      );
      if (primaryIdx == -1) {
        primaryIdx = result.indexWhere((c) => c.attribute == primaryAttr);
      }
      if (primaryIdx > 0) {
        final leader = result.removeAt(primaryIdx);
        result.insert(0, leader);
      }
    }
    return result;
  }

  /// 기존 방식 추천 덱 편성 (약점 속성 × 순수 수치 총합 극대화 0/1 배낭 DP)
  static List<CardModel> _buildClassicWeaknessDeck(
    List<CardModel> pool, {
    List<CardAttribute>? preferredAttributes,
  }) {
    int classicScore(CardModel card) {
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
        if (resisted != null && card.attribute == resisted) {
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

    int compareClassic(CardModel a, CardModel b) =>
        classicScore(b).compareTo(classicScore(a));

    final mrs = pool.where((c) => c.rarity == 'MR').toList()
      ..sort(compareClassic);
    final urs = pool.where((c) => c.rarity == 'UR').toList()
      ..sort(compareClassic);
    final srs = pool.where((c) => c.rarity != 'MR' && c.rarity != 'UR').toList()
      ..sort(compareClassic);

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
      final cVal = classicScore(card);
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
      result.sort(compareClassic);
      final primaryAttr = preferredAttributes.first;
      final primaryIdx = result.indexWhere((c) => c.attribute == primaryAttr);
      if (primaryIdx > 0) {
        final leader = result.removeAt(primaryIdx);
        result.insert(0, leader);
      }
    }

    return result;
  }

  /// 실전 전투 튜토리얼용 4직업 저레어도(SR) 저코스트 고정 덱 생성
  ///
  /// 1~3턴 동안 약점 공략(불·물), 방어/힐, 4체인 체험이 원활하도록 실제 DB의 SR 카드를 선별합니다.
  static Map<JobClass, List<CardModel>> buildTutorialDecks() {
    final decks = <JobClass, List<CardModel>>{};
    for (final job in JobClass.values) {
      final pool = getCardPoolByJob(job)
          .where((c) => !c.isCommon && c.rarity == 'SR')
          .toList();

      int tutorialScore(CardModel c) {
        int score = c.value;
        if (c.cost <= 2) {
          score += 5000;
        } else if (c.cost == 3) {
          score += 2500;
        }
        if (c.attribute == CardAttribute.water ||
            c.attribute == CardAttribute.fire) {
          score += 4000;
        }
        if (isJobSignatureCard(c, job)) {
          score += 3000;
        }
        return score;
      }

      pool.sort((a, b) => tutorialScore(b).compareTo(tutorialScore(a)));
      final picked = pool.take(10).toList();
      if (picked.length < 10) {
        final fallback = getCardPoolByJob(job)
            .where((c) => !picked.any((p) => p.id == c.id))
            .take(10 - picked.length);
        picked.addAll(fallback);
      }
      decks[job] = picked;
    }
    return decks;
  }
}

class _RecommendedDeckState {
  final int value;
  final List<CardModel> cards;
  const _RecommendedDeckState(this.value, this.cards);
}
