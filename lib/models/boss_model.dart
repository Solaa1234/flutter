import 'art_assets.dart';
import 'card_model.dart';

/// 레이드 보스 식별자
enum BossId {
  oltrite('동화형 올트리트'),
  chimeraDragon('키메라 드래곤'),
  windDragon('1등급 윈드 드래곤'),
  chunhyang('가희형 춘향');

  final String displayName;
  const BossId(this.displayName);
}

/// 보스 부위 종류 (본체, 무기, 방패)
enum BossPartType {
  body('본체'),
  weapon('무기'),
  shield('방패');

  final String label;
  const BossPartType(this.label);
}

/// 보스 공격 유형 (물리 / 마법)
enum BossAttackKind {
  physical('물리'),
  magic('마법');

  final String label;
  const BossAttackKind(this.label);
}

/// 보스의 턴별 행동 패턴 정보
class BossTurnPattern {
  final String name;
  final BossAttackKind attackKind;
  final bool isAoe;
  final double patternMultiplier;
  final String summary;

  const BossTurnPattern({
    required this.name,
    required this.attackKind,
    required this.isAoe,
    required this.patternMultiplier,
    required this.summary,
  });
}

/// 보스 개별 부위 모델
class BossPartModel {
  final BossPartType type;
  final String name;
  final CardAttribute attribute;
  final int maxHp;
  int currentHp;
  bool isDestroyed;

  BossPartModel({
    required this.type,
    required this.name,
    required this.attribute,
    required this.maxHp,
    int? currentHp,
    this.isDestroyed = false,
  }) : currentHp = (currentHp ?? maxHp).clamp(0, maxHp);

  /// 피해를 적용하고 파괴 여부를 갱신합니다. 실제 입힌 피해량을 반환합니다.
  int takeDamage(int damage) {
    if (isDestroyed || damage <= 0) return 0;

    final actualDamage = damage.clamp(0, currentHp);
    currentHp -= damage;
    if (currentHp <= 0) {
      currentHp = 0;
      isDestroyed = true;
    }
    return actualDamage;
  }

  /// HP 잔여 비율 (0.0 ~ 1.0)
  double get hpRatio => maxHp > 0 ? (currentHp / maxHp).clamp(0.0, 1.0) : 0.0;

  BossPartModel copyWith({
    BossPartType? type,
    String? name,
    CardAttribute? attribute,
    int? maxHp,
    int? currentHp,
    bool? isDestroyed,
  }) {
    return BossPartModel(
      type: type ?? this.type,
      name: name ?? this.name,
      attribute: attribute ?? this.attribute,
      maxHp: maxHp ?? this.maxHp,
      currentHp: currentHp ?? this.currentHp,
      isDestroyed: isDestroyed ?? this.isDestroyed,
    );
  }

  @override
  String toString() =>
      '$name [속성: ${attribute.label}, HP: $currentHp/$maxHp, 파괴: $isDestroyed]';
}

/// 3개 부위(본체, 무기, 방패)를 가진 레이드 보스 모델
class BossModel {
  final BossId id;
  final String name;
  final String artAssetPath;
  final String difficultyLabel;
  final String strategyHint;
  final String weaponDestroyMessage;
  final String shieldDestroyMessage;
  final double shieldReductionRate;
  final bool isSinglePart;
  final BossPartModel body;
  final BossPartModel weapon;
  final BossPartModel shield;
  int enrageStack;
  int selfBuffStack;
  final int baseAttack;

  BossModel({
    this.id = BossId.oltrite,
    required this.name,
    this.artAssetPath = ArtAssets.bossOltrite,
    this.difficultyLabel = '특급',
    this.strategyHint = '전투 개시! 화속성으로 콩나무 [무기]를 우선 파괴하세요.',
    this.weaponDestroyMessage =
        '🌿 [콩나무 파괴!] 전체 공격 패턴이 봉인되고 공격력이 50% 감소합니다!',
    this.shieldDestroyMessage =
        '🎵 [하프 파괴!] 보스의 배리어가 해제되어 피해 경감(25%)이 사라집니다!',
    this.shieldReductionRate = 0.25,
    this.isSinglePart = false,
    required this.body,
    required this.weapon,
    required this.shield,
    this.enrageStack = 0,
    this.selfBuffStack = 0,
    this.baseAttack = 40000,
  });

  /// 보스의 활성 부위 구성 리스트 (단일 보스면 본체만 포함)
  List<BossPartModel> get parts =>
      isSinglePart ? [body] : [body, weapon, shield];

  /// 아직 파괴되지 않은 부위 리스트
  List<BossPartModel> get activeParts =>
      parts.where((p) => !p.isDestroyed).toList();

  /// 특정 부위 조회 (단일 보스일 경우 항상 본체 반환)
  BossPartModel getPart(BossPartType type) {
    if (isSinglePart) return body;
    switch (type) {
      case BossPartType.body:
        return body;
      case BossPartType.weapon:
        return weapon;
      case BossPartType.shield:
        return shield;
    }
  }

  /// 특정 속성 방어자를 2.0배로 공략할 수 있는 약점 공격 속성 반환
  static CardAttribute weaknessOf(CardAttribute target) {
    switch (target) {
      case CardAttribute.fire:
        return CardAttribute.water;
      case CardAttribute.water:
        return CardAttribute.wind;
      case CardAttribute.wind:
        return CardAttribute.fire;
      case CardAttribute.light:
        return CardAttribute.dark;
      case CardAttribute.dark:
        return CardAttribute.light;
    }
  }

  /// 이 보스를 공략할 때 추천되는 약점 속성 우선순위 목록 반환
  List<CardAttribute> get recommendedWeaknessAttributes {
    if (isSinglePart) {
      return [weaknessOf(body.attribute)];
    }
    final result = <CardAttribute>[weaknessOf(body.attribute)];
    final weaponWeak = weaknessOf(weapon.attribute);
    if (!result.contains(weaponWeak)) {
      result.add(weaponWeak);
    }
    final shieldWeak = weaknessOf(shield.attribute);
    if (!result.contains(shieldWeak)) {
      result.add(shieldWeak);
    }
    return result;
  }

  /// 무기 파괴 여부 (단일 보스는 파츠가 없으므로 항상 false)
  bool get isWeaponDestroyed => !isSinglePart && weapon.isDestroyed;

  /// 방패 파괴 여부 (단일 보스는 방패 배리어가 없으므로 항상 true)
  bool get isShieldDestroyed => isSinglePart || shield.isDestroyed;

  /// 본체 HP가 0이 되면 보스 토벌 (전투 승리)
  bool get isDefeated => body.isDestroyed || body.currentHp <= 0;

  /// 턴 종료 시 광폭화 스택 중첩 증가
  void increaseEnrageStack() {
    enrageStack++;
  }

  /// 보스 자가 버프 스택 증가 (예: 윈드 드래곤 짝수 턴 등 공명, 최대 3중첩)
  void increaseSelfBuffStack() {
    if (selfBuffStack < 3) {
      selfBuffStack++;
    }
  }

  /// 보스 공격력 배율 (기본 1.0 + 광폭화 스택당 +20% + 자가버프 스택당 +10%, 무기 파괴 시 50% 감소)
  double get attackMultiplier {
    double mult = 1.0 + (enrageStack * 0.20) + (selfBuffStack * 0.10);
    if (isWeaponDestroyed) {
      mult *= 0.50;
    }
    return mult;
  }

  /// 방패 배리어 피해 경감율 (유지 시 shieldReductionRate 경감, 파괴 시 0%)
  double get defenseReduction {
    if (isShieldDestroyed) {
      return 0.0;
    }
    return shieldReductionRate;
  }

  /// 현재 턴 보스 기본 공격 데미지 계산 (패턴 배율 적용 전)
  int calculateTurnAttack() {
    return (baseAttack * attackMultiplier).round();
  }

  /// 보스별 턴별 행동 패턴 산출
  BossTurnPattern getPatternForTurn(int turn) {
    final isOdd = turn.isOdd;

    if (id == BossId.chimeraDragon) {
      if (!isWeaponDestroyed) {
        if (isOdd) {
          return const BossTurnPattern(
            name: '인페르노 브레스',
            attackKind: BossAttackKind.magic,
            isAoe: true,
            patternMultiplier: 1.05,
            summary: '예고: 홀수턴 · 마법 전체 브레스',
          );
        }
        return const BossTurnPattern(
          name: '키메라 대지 강타',
          attackKind: BossAttackKind.physical,
          isAoe: true,
          patternMultiplier: 1.0,
          summary: '예고: 짝수턴 · 물리 전체난동',
        );
      }

      if (!isShieldDestroyed) {
        if (isOdd) {
          return const BossTurnPattern(
            name: '화염 잔여 마력탄',
            attackKind: BossAttackKind.magic,
            isAoe: false,
            patternMultiplier: 1.0,
            summary: '예고: 홀수턴 · 단일 마법탄',
          );
        }
        return const BossTurnPattern(
          name: '폭풍 발톱 강습',
          attackKind: BossAttackKind.physical,
          isAoe: false,
          patternMultiplier: 1.0,
          summary: '예고: 짝수턴 · 단일 물리강습',
        );
      }

      return BossTurnPattern(
        name: '용의 격노: 종말의 포효',
        attackKind: isOdd ? BossAttackKind.magic : BossAttackKind.physical,
        isAoe: true,
        patternMultiplier: 1.25,
        summary: '예고: 부위 전파괴 폭주 · ${isOdd ? '마법' : '물리'} 전체공격',
      );
    }

    if (id == BossId.chunhyang) {
      if (!isWeaponDestroyed) {
        if (turn % 3 == 0) {
          return const BossTurnPattern(
            name: '절명: 빙결 선녀무',
            attackKind: BossAttackKind.magic,
            isAoe: true,
            patternMultiplier: 1.15,
            summary: '예고: 3턴 주기 · 방어관통(70%) 마법 대폭격!',
          );
        }
        if (isOdd) {
          return const BossTurnPattern(
            name: '한빙의 가락',
            attackKind: BossAttackKind.magic,
            isAoe: true,
            patternMultiplier: 0.90,
            summary: '예고: 홀수턴 · 방어관통(70%) 마법 전체공격',
          );
        }
        return const BossTurnPattern(
          name: '서리 부채춤',
          attackKind: BossAttackKind.physical,
          isAoe: true,
          patternMultiplier: 0.95,
          summary: '예고: 짝수턴 · 방어관통(70%) 물리 전체공격',
        );
      }

      if (!isShieldDestroyed) {
        if (isOdd) {
          return const BossTurnPattern(
            name: '가야금 빙결탄',
            attackKind: BossAttackKind.magic,
            isAoe: false,
            patternMultiplier: 0.95,
            summary: '예고: 홀수턴 · 방어관통 단일 마법탄',
          );
        }
        return const BossTurnPattern(
          name: '냉기 비단 일격',
          attackKind: BossAttackKind.physical,
          isAoe: false,
          patternMultiplier: 0.95,
          summary: '예고: 짝수턴 · 방어관통 단일 물리강타',
        );
      }

      return BossTurnPattern(
        name: '춘향의 절창: 혹한의 종곡',
        attackKind: isOdd ? BossAttackKind.magic : BossAttackKind.physical,
        isAoe: true,
        patternMultiplier: 1.25,
        summary: '예고: 부위 전파괴 폭주 · 방어관통 ${isOdd ? '마법' : '물리'} 전체공격',
      );
    }

    if (id == BossId.windDragon) {
      if (turn == 1) {
        return const BossTurnPattern(
          name: '질풍의 갈고리 발톱',
          attackKind: BossAttackKind.physical,
          isAoe: false,
          patternMultiplier: 1.0,
          summary: '예고: 1턴 · 물리 단일강타',
        );
      }
      if (turn == 3) {
        return const BossTurnPattern(
          name: '1등급 질풍 브레스',
          attackKind: BossAttackKind.magic,
          isAoe: true,
          patternMultiplier: 1.20,
          summary: '예고: 3턴(5코) · 강력 마법 전체 브레스!',
        );
      }
      if (isOdd) {
        return const BossTurnPattern(
          name: '광풍 발톱 휩쓸기',
          attackKind: BossAttackKind.physical,
          isAoe: true,
          patternMultiplier: 1.10,
          summary: '예고: 홀수턴 · 물리 전체공격',
        );
      }
      return const BossTurnPattern(
        name: '폭풍 날개 공명 & 선풍',
        attackKind: BossAttackKind.magic,
        isAoe: true,
        patternMultiplier: 1.05,
        summary: '예고: 짝수턴 · 자가버프 & 마법 전체공격',
      );
    }

    if (!isWeaponDestroyed) {
      if (isOdd) {
        return const BossTurnPattern(
          name: '콩나무 덩굴 강타 & 포효',
          attackKind: BossAttackKind.physical,
          isAoe: true,
          patternMultiplier: 1.0,
          summary: '예고: 홀수턴 · 물리 전체공격',
        );
      }
      return const BossTurnPattern(
        name: '동화형 올트리트 마법 파동',
        attackKind: BossAttackKind.magic,
        isAoe: true,
        patternMultiplier: 1.05,
        summary: '예고: 짝수턴 · 마법 전체공격',
      );
    }

    // 콩나무 선파괴 완료 후 하프만 남은 상태: 단일 공격으로 약화
    if (!isShieldDestroyed) {
      if (isOdd) {
        return const BossTurnPattern(
          name: '올트리트 단일 물리 일격',
          attackKind: BossAttackKind.physical,
          isAoe: false,
          patternMultiplier: 1.0,
          summary: '예고: 홀수턴 · 단일 물리강타',
        );
      }
      return const BossTurnPattern(
        name: '하프 공명 마법탄',
        attackKind: BossAttackKind.magic,
        isAoe: false,
        patternMultiplier: 1.0,
        summary: '예고: 짝수턴 · 단일 마법탄',
      );
    }

    // 콩나무 + 하프 모두 파괴 시: 본체 최후의 발악 (전체 난사)
    return BossTurnPattern(
      name: '폭주: 동화의 종말',
      attackKind: isOdd ? BossAttackKind.physical : BossAttackKind.magic,
      isAoe: true,
      patternMultiplier: 1.25,
      summary: '예고: 부위 전파괴 폭주 · ${isOdd ? '물리' : '마법'} 전체공격',
    );
  }

  /// 보스 ID 기반 생성 팩토리
  factory BossModel.createById(BossId id) {
    switch (id) {
      case BossId.oltrite:
        return BossModel.createOltrite();
      case BossId.chimeraDragon:
        return BossModel.createChimeraDragon();
      case BossId.windDragon:
        return BossModel.createWindDragon();
      case BossId.chunhyang:
        return BossModel.createChunhyang();
    }
  }

  /// 동화형 올트리트 보스 생성 팩토리 (MR/UR 50 CP 카드 풀 맞춤 밸런스)
  factory BossModel.createOltrite() {
    return BossModel(
      name: '동화형 올트리트',
      baseAttack: 85000,
      body: BossPartModel(
        type: BossPartType.body,
        name: '본체 [올트리트]',
        attribute: CardAttribute.fire, // 화속성 (물 약점)
        maxHp: 220000,
      ),
      weapon: BossPartModel(
        type: BossPartType.weapon,
        name: '콩나무 [무기]',
        attribute: CardAttribute.wind, // 풍속성 (불 약점 · 선파괴 권장)
        maxHp: 105000,
      ),
      shield: BossPartModel(
        type: BossPartType.shield,
        name: '하프 [방패]',
        attribute: CardAttribute.fire, // 화속성 (물 약점 · 배리어 유지)
        maxHp: 85000,
      ),
    );
  }

  /// 원작 튜토리얼 영상(mXLgYO5gL2c) 스타일 연습용 드래곤 보스 생성 팩토리
  ///
  /// 단일 HP 바의 풍속성(불 약점) 드래곤으로, SR 고정 덱에서 1~3턴 가이드 후 안전하게 토벌할 수 있습니다.
  factory BossModel.createTutorialDragon() {
    return BossModel(
      id: BossId.windDragon,
      name: '훈련용 드래곤 (튜토리얼)',
      artAssetPath: ArtAssets.bossWindDragon,
      difficultyLabel: '초급 · 튜토리얼',
      strategyHint:
          '우아사하: 거대한 드래곤이 나타났습니다! 1~4턴 동안 4직업을 차례로 체험해 보아요.',
      weaponDestroyMessage: '',
      shieldDestroyMessage: '',
      shieldReductionRate: 0.0,
      isSinglePart: true,
      baseAttack: 16000,
      body: BossPartModel(
        type: BossPartType.body,
        name: '본체 [훈련용 드래곤]',
        attribute: CardAttribute.wind, // 풍속성 (불 약점)
        maxHp: 220000,
      ),
      weapon: BossPartModel(
        type: BossPartType.weapon,
        name: '미사용',
        attribute: CardAttribute.wind,
        maxHp: 0,
        isDestroyed: true,
      ),
      shield: BossPartModel(
        type: BossPartType.shield,
        name: '미사용',
        attribute: CardAttribute.wind,
        maxHp: 0,
        isDestroyed: true,
      ),
    );
  }

  /// 실전 전투 튜토리얼 전용 저난이도 연습 보스 생성 팩토리 (하위 호환 별칭)
  factory BossModel.createTutorialOltrite() => BossModel.createTutorialDragon();

  /// 키메라 드래곤 (초특급 · 광/암 복합 속성 오리지널 보스) 보스 생성 팩토리
  factory BossModel.createChimeraDragon() {
    return BossModel(
      id: BossId.chimeraDragon,
      name: '키메라 드래곤',
      artAssetPath: ArtAssets.bossChimeraDragon,
      difficultyLabel: '초특급',
      strategyHint:
          '전투 개시! 빛속성으로 어둠 파츠(화염 턱 [무기])를 선파괴하고, 어둠속성으로 빛 본체를 집중 공략하세요.',
      weaponDestroyMessage:
          '🔥 [화염 턱 파괴!] 인페르노 브레스가 봉인되고 공격력이 50% 감소합니다!',
      shieldDestroyMessage:
          '🌪 [폭풍 날개 파괴!] 용의 비늘 배리어(30%)가 해제됩니다!',
      shieldReductionRate: 0.30,
      baseAttack: 105000,
      body: BossPartModel(
        type: BossPartType.body,
        name: '본체 [키메라 드래곤]',
        attribute: CardAttribute.light, // 빛속성 (어둠 약점)
        maxHp: 280000,
      ),
      weapon: BossPartModel(
        type: BossPartType.weapon,
        name: '화염 턱 [무기]',
        attribute: CardAttribute.dark, // 어둠속성 (빛 약점)
        maxHp: 130000,
      ),
      shield: BossPartModel(
        type: BossPartType.shield,
        name: '폭풍 날개 [방패]',
        attribute: CardAttribute.dark, // 어둠속성 (빛 약점)
        maxHp: 105000,
      ),
    );
  }

  /// 1등급 윈드 드래곤 (초특급 · 단일 보스) 생성 팩토리
  factory BossModel.createWindDragon() {
    return BossModel(
      id: BossId.windDragon,
      name: '1등급 윈드 드래곤',
      artAssetPath: ArtAssets.bossWindDragon,
      difficultyLabel: '초특급',
      strategyHint:
          '전투 개시! 양옆 파츠가 없는 풍속성 단일 보스입니다! 화속성 카드로 집중 공략하세요.',
      weaponDestroyMessage: '',
      shieldDestroyMessage: '',
      shieldReductionRate: 0.0,
      isSinglePart: true,
      baseAttack: 130000,
      body: BossPartModel(
        type: BossPartType.body,
        name: '본체 [윈드 드래곤]',
        attribute: CardAttribute.wind, // 풍속성 (불 약점)
        maxHp: 480000,
      ),
      weapon: BossPartModel(
        type: BossPartType.weapon,
        name: '미사용',
        attribute: CardAttribute.wind,
        maxHp: 0,
        isDestroyed: true,
      ),
      shield: BossPartModel(
        type: BossPartType.shield,
        name: '미사용',
        attribute: CardAttribute.wind,
        maxHp: 0,
        isDestroyed: true,
      ),
    );
  }

  /// 가희형 춘향 (지옥급 · 도전 3부위 방어관통 보스) 생성 팩토리
  ///
  /// MR/UR 50 CP 카드 풀(풍속성 약점 체인 화력·부호 동요 버프·가희 힐량)에 맞춰 HP·공격력을 조정했습니다.
  factory BossModel.createChunhyang() {
    return BossModel(
      id: BossId.chunhyang,
      name: '가희형 춘향',
      artAssetPath: ArtAssets.bossChunhyang,
      difficultyLabel: '지옥급',
      strategyHint:
          '전투 개시! 춘향의 한빙 공명이 방어막 너머로 스며듭니다. 거센 공세로 동요를 이끌어내면 역전의 빈틈이 열립니다!',
      weaponDestroyMessage:
          '❄️ [빙결 선녀부채 파괴!] 3턴 주기 대폭격이 봉인되고 공격력이 50% 감소합니다!',
      shieldDestroyMessage:
          '🎵 [한빙 가야금 파괴!] 빙결 선율 배리어(35%)가 해제됩니다!',
      shieldReductionRate: 0.35,
      baseAttack: 95000,
      body: BossPartModel(
        type: BossPartType.body,
        name: '본체 [가희형 춘향]',
        attribute: CardAttribute.water, // 빙/물속성 (바람 약점)
        maxHp: 380000,
      ),
      weapon: BossPartModel(
        type: BossPartType.weapon,
        name: '빙결 선녀부채 [무기]',
        attribute: CardAttribute.water, // 빙/물속성 (바람 약점 · 선파괴 권장)
        maxHp: 155000,
      ),
      shield: BossPartModel(
        type: BossPartType.shield,
        name: '한빙 가야금 [방패]',
        attribute: CardAttribute.water, // 빙/물속성 (바람 약점 · 배리어 유지)
        maxHp: 125000,
      ),
    );
  }
}
