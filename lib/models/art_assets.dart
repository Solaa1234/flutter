import 'package:flutter/material.dart';

import 'card_model.dart';

/// MVP용 오리지널 2D AI 아트워크 에셋 경로 매핑 헬퍼
class ArtAssets {
  static const String bossChimeraDragon = 'assets/images/boss_chimera_dragon.jpg';
  static const String bossOltrite = 'assets/images/boss_oltrite.jpg';
  static const String bossWindDragon = 'assets/images/boss_wind_dragon.jpg';

  /// 직업별 상반신(1/2) 캐릭터 포트레이트 경로 반환 (전투 · 덱 편성 · 결과 화면용)
  static String jobPortraitPath(JobClass job) {
    switch (job) {
      case JobClass.mercenary:
        return 'assets/images/job_mercenary.png';
      case JobClass.wealthy:
        return 'assets/images/job_wealthy.png';
      case JobClass.thief:
        return 'assets/images/job_thief.png';
      case JobClass.bard:
        return 'assets/images/job_bard.png';
    }
  }

  /// 직업별 전신 캐릭터 일러스트 경로 반환 (로비 화면용)
  static String jobFullPortraitPath(JobClass job) {
    switch (job) {
      case JobClass.mercenary:
        return 'assets/images/job_mercenary_full.png';
      case JobClass.wealthy:
        return 'assets/images/job_wealthy_full.png';
      case JobClass.thief:
        return 'assets/images/job_thief_full.png';
      case JobClass.bard:
        return 'assets/images/job_bard_full.png';
    }
  }

  /// 직업 × 속성 조합별 카드 대표 일러스트 경로 반환
  static String cardArtPath(CardModel card) {
    switch (card.job) {
      case JobClass.mercenary:
        switch (card.attribute) {
          case CardAttribute.fire:
            return 'assets/images/card_mercenary_fire.jpg';
          case CardAttribute.wind:
            return 'assets/images/card_mercenary_wind.jpg';
          case CardAttribute.water:
            return 'assets/images/card_mercenary_water.jpg';
        }
      case JobClass.wealthy:
        switch (card.attribute) {
          case CardAttribute.fire:
            return 'assets/images/card_wealthy_fire.jpg';
          case CardAttribute.wind:
            return 'assets/images/card_wealthy_wind.jpg';
          case CardAttribute.water:
            return 'assets/images/card_wealthy_water.jpg';
        }
      case JobClass.thief:
        switch (card.attribute) {
          case CardAttribute.fire:
            return 'assets/images/card_thief_fire.jpg';
          case CardAttribute.wind:
          case CardAttribute.water:
            return 'assets/images/card_thief_water.jpg';
        }
      case JobClass.bard:
        return 'assets/images/card_bard_water.jpg';
    }
  }

  /// 전용 속성 아트가 아닌 공용 폴백 이미지일 때 속성 틴트 색상 반환
  static Color? fallbackTintColor(CardModel card) {
    final isThiefWindFallback =
        card.job == JobClass.thief && card.attribute == CardAttribute.wind;
    final isBardFallback =
        card.job == JobClass.bard && card.attribute != CardAttribute.water;

    if (!isThiefWindFallback && !isBardFallback) {
      return null;
    }

    switch (card.attribute) {
      case CardAttribute.fire:
        return Colors.deepOrange.withValues(alpha: 0.35);
      case CardAttribute.wind:
        return Colors.teal.withValues(alpha: 0.35);
      case CardAttribute.water:
        return Colors.blue.withValues(alpha: 0.35);
    }
  }

  /// 카드 아트워크 위젯 빌더 (폴백 시 속성 틴트 적용)
  static Widget buildCardArtImage(
    CardModel card, {
    BoxFit fit = BoxFit.cover,
    double dimOpacity = 0.0,
  }) {
    final tint = fallbackTintColor(card);
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          cardArtPath(card),
          fit: fit,
          color: tint,
          colorBlendMode: tint != null ? BlendMode.srcATop : null,
        ),
        if (dimOpacity > 0)
          ColoredBox(color: Colors.black.withValues(alpha: dimOpacity)),
      ],
    );
  }
}
