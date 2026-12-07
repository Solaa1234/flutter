import 'card_model.dart';

/// 방어막 및 디버프가 대응하는 피해 유형 (물리 / 마법 / 전체)
enum SkillDamageChannel {
  physical('물리', '물방', '물디'),
  magic('마법', '마방', '마디'),
  all('전체', '전방', '전디');

  final String label;
  final String defenseTag;
  final String debuffTag;

  const SkillDamageChannel(this.label, this.defenseTag, this.debuffTag);
}

/// 카드의 스킬 텍스트와 특성을 파싱한 구조화 전투 효과 명세
class CardSkillSpec {
  final bool isAoe;
  final bool isMagicAttack;
  final SkillDamageChannel defenseChannel;
  final SkillDamageChannel debuffChannel;
  final double attackBuffPercent;
  final double critChanceBonus;
  final int buffDurationTurns;
  final int chainBonusThreshold;
  final double defenseDownRate;
  final bool isMultiTurnDefense;
  final List<String> tags;

  const CardSkillSpec({
    this.isAoe = false,
    this.isMagicAttack = false,
    this.defenseChannel = SkillDamageChannel.all,
    this.debuffChannel = SkillDamageChannel.all,
    this.attackBuffPercent = 0.0,
    this.critChanceBonus = 0.0,
    this.buffDurationTurns = 1,
    this.chainBonusThreshold = 0,
    this.defenseDownRate = 0.0,
    this.isMultiTurnDefense = false,
    this.tags = const [],
  });

  factory CardSkillSpec.fromCard(CardModel card) {
    final full = card.fullTitle ?? '';
    String skillText = card.effect;

    final skillMatch = RegExp(
      r'스킬\s*\(각성\)\s*(.+?)(?=\s+카드\s*설명|$)',
    ).firstMatch(full);
    if (skillMatch != null) {
      final extracted = skillMatch.group(1)?.trim() ?? '';
      if (extracted.isNotEmpty) {
        skillText = '$extracted ${card.effect}';
      }
    }

    final isAoe = !card.isDefenseCard &&
        !card.isHealCard &&
        skillText.contains('적 전체');

    final isMagicAttack = card.job == JobClass.thief ||
        card.isCommon ||
        skillText.contains('마법검') ||
        skillText.contains('마법 /') ||
        skillText.contains('마법 대미지');

    final hasPhysicalWord = skillText.contains('물리');
    final hasMagicWord = skillText.contains('마법');
    final hasAllDefWord =
        skillText.contains('전체 방어') || skillText.contains('모든 대미지') || skillText.contains('모든 데미지');

    SkillDamageChannel defenseChannel = SkillDamageChannel.all;
    if (card.isDefenseCard) {
      if (hasAllDefWord || (hasPhysicalWord && hasMagicWord)) {
        defenseChannel = SkillDamageChannel.all;
      } else if (hasMagicWord) {
        defenseChannel = SkillDamageChannel.magic;
      } else if (hasPhysicalWord) {
        defenseChannel = SkillDamageChannel.physical;
      }
    }

    SkillDamageChannel debuffChannel = SkillDamageChannel.all;
    if (card.isDebuffCard) {
      if (hasAllDefWord || (hasPhysicalWord && hasMagicWord)) {
        debuffChannel = SkillDamageChannel.all;
      } else if (RegExp(r'마법\s*(대미지|데미지|공격).*?(감소|다운|하락)').hasMatch(skillText)) {
        debuffChannel = SkillDamageChannel.magic;
      } else if (RegExp(r'물리\s*(대미지|데미지|공격).*?(감소|다운|하락)').hasMatch(skillText)) {
        debuffChannel = SkillDamageChannel.physical;
      }
    }

    double attackBuffPercent = 0.0;
    final hasAtkBuffKeyword = RegExp(
      r'물리\s*대미지.*상승|마법\s*대미지.*상승|모든\s*대미지\s*상승',
    ).hasMatch(skillText);
    if (hasAtkBuffKeyword && !card.isDefenseCard) {
      attackBuffPercent = 0.15;
    } else if (card.isHealCard && (card.rarity == 'UR' || card.cost >= 4)) {
      attackBuffPercent = 0.10;
    } else if (card.isCommon) {
      attackBuffPercent = 0.08;
    }

    final critChanceBonus = skillText.contains('크리티컬') ? 0.35 : 0.0;

    final isMultiTurnDefense =
        card.isDefenseCard && (card.rarity == 'UR' || card.cost >= 4);

    int buffDurationTurns = 1;
    if (skillText.contains('3턴')) {
      buffDurationTurns = 3;
    } else if (skillText.contains('2턴')) {
      buffDurationTurns = 2;
    } else if (attackBuffPercent > 0 || critChanceBonus > 0 || isMultiTurnDefense) {
      buffDurationTurns = 2;
    }

    int chainBonusThreshold = 0;
    if (RegExp(r'3\s*체인\s*이상').hasMatch(skillText)) {
      chainBonusThreshold = 3;
    } else if (RegExp(r'2\s*체인\s*이상').hasMatch(skillText)) {
      chainBonusThreshold = 2;
    }

    final defenseDownRate =
        RegExp(r'방어력.*하락|방어.*감소').hasMatch(skillText) ? 0.15 : 0.0;

    final tags = <String>[];
    if (isAoe) tags.add('전체');
    if (card.isDefenseCard) {
      tags.add(defenseChannel.defenseTag);
    } else if (card.isDebuffCard && debuffChannel != SkillDamageChannel.all) {
      tags.add(debuffChannel.debuffTag);
    }
    if (isMultiTurnDefense) tags.add('2T방어');
    if (attackBuffPercent > 0) {
      tags.add(
        card.isHealCard || card.isCommon
            ? '공지원'
            : '공+${(attackBuffPercent * 100).round()}%',
      );
    }
    if (critChanceBonus > 0) tags.add('크리+');
    if (defenseDownRate > 0) tags.add('방깎');
    if (chainBonusThreshold > 0) tags.add('${chainBonusThreshold}C강화');

    return CardSkillSpec(
      isAoe: isAoe,
      isMagicAttack: isMagicAttack,
      defenseChannel: defenseChannel,
      debuffChannel: debuffChannel,
      attackBuffPercent: attackBuffPercent,
      critChanceBonus: critChanceBonus,
      buffDurationTurns: buffDurationTurns,
      chainBonusThreshold: chainBonusThreshold,
      defenseDownRate: defenseDownRate,
      isMultiTurnDefense: isMultiTurnDefense,
      tags: tags.take(3).toList(),
    );
  }
}
