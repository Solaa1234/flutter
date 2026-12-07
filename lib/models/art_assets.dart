import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'card_model.dart';

/// 오리지널 2D 아트워크 및 카드별 개별 이미지(`assets/images/cards/<id>.png|jpg|webp`) 자동 매핑 헬퍼
class ArtAssets {
  static const String bossChimeraDragon = 'assets/images/boss_chimera_dragon.jpg';
  static const String bossOltrite = 'assets/images/boss_oltrite.jpg';
  static const String bossWindDragon = 'assets/images/boss_wind_dragon.jpg';
  static const String bossChunhyang = 'assets/images/boss_chunhyang.jpg';
  static const String tutorialScathach = 'assets/images/tutorial_scathach.png';

  static final Set<String> _registeredCardImagePaths = {};

  /// 앱 시작 시 번들에 포함된 `assets/images/cards/` 개별 카드 이미지 목록을 인덱싱합니다.
  static Future<void> loadCardImageManifest() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      _registeredCardImagePaths
        ..clear()
        ..addAll(
          manifest
              .listAssets()
              .where((path) => path.startsWith('assets/images/cards/')),
        );
    } catch (_) {
      // 테스트 환경 등 AssetManifest 미초기화 시 안전하게 무시
    }
  }

  /// 테스트용 개별 카드 이미지 경로 등록 헬퍼
  static void registerCardImagePathsForTest(Iterable<String> paths) {
    _registeredCardImagePaths
      ..clear()
      ..addAll(paths);
  }

  /// 해당 카드의 개별 전용 이미지(전신 일러스트 우선, 없으면 `_icon` 썸네일)가 존재하는지 확인합니다.
  static String? customCardArtPath(CardModel card) {
    if (card.imageAsset != null && card.imageAsset!.isNotEmpty) {
      return card.imageAsset;
    }
    const extensions = ['png', 'jpg', 'jpeg', 'webp'];
    final baseId = card.id.endsWith('_ur')
        ? card.id.substring(0, card.id.length - 3)
        : null;
    final candidateIds = <String>[
      card.id,
      ?baseId,
      '${card.id}_icon',
      if (baseId != null) '${baseId}_icon',
    ];
    for (final id in candidateIds) {
      for (final ext in extensions) {
        final candidate = 'assets/images/cards/$id.$ext';
        if (_registeredCardImagePaths.contains(candidate)) {
          return candidate;
        }
      }
    }
    return null;
  }

  /// 카드 이미지가 소형 정사각형 아이콘(`*_icon.*`)만 보유한 카드인지 여부
  static bool isIconOnlyCard(CardModel card) {
    final path = customCardArtPath(card);
    return path != null && path.contains('_icon.');
  }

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

  /// 카드별 개별 이미지 우선 반환, 미존재 시 공용/직업×속성 전용 일러스트로 폴백
  static String cardArtPath(CardModel card) {
    final custom = customCardArtPath(card);
    if (custom != null) return custom;
    return representativeArtPath(card);
  }

  /// 공용 또는 직업×속성 대표 고해상도 일러스트 경로 반환
  static String representativeArtPath(CardModel card) {
    if (card.isCommon) {
      return 'assets/images/card_common_all.jpg';
    }

    switch (card.job) {
      case JobClass.mercenary:
        switch (card.attribute) {
          case CardAttribute.fire:
          case CardAttribute.light:
            return 'assets/images/card_mercenary_fire.jpg';
          case CardAttribute.wind:
            return 'assets/images/card_mercenary_wind.jpg';
          case CardAttribute.water:
          case CardAttribute.dark:
            return 'assets/images/card_mercenary_water.jpg';
        }
      case JobClass.wealthy:
        switch (card.attribute) {
          case CardAttribute.fire:
          case CardAttribute.light:
            return 'assets/images/card_wealthy_fire.jpg';
          case CardAttribute.wind:
            return 'assets/images/card_wealthy_wind.jpg';
          case CardAttribute.water:
          case CardAttribute.dark:
            return 'assets/images/card_wealthy_water.jpg';
        }
      case JobClass.thief:
        switch (card.attribute) {
          case CardAttribute.fire:
          case CardAttribute.light:
            return 'assets/images/card_thief_fire.jpg';
          case CardAttribute.wind:
            return 'assets/images/card_thief_wind.jpg';
          case CardAttribute.water:
          case CardAttribute.dark:
            return 'assets/images/card_thief_water.jpg';
        }
      case JobClass.bard:
        switch (card.attribute) {
          case CardAttribute.fire:
          case CardAttribute.light:
            return 'assets/images/card_bard_fire.jpg';
          case CardAttribute.wind:
            return 'assets/images/card_bard_wind.jpg';
          case CardAttribute.water:
          case CardAttribute.dark:
            return 'assets/images/card_bard_water.jpg';
        }
    }
  }

  /// 모든 직업 × 속성 및 공용 카드에 전용 일러스트가 배치되어 폴백 틴트가 필요 없음
  static Color? fallbackTintColor(CardModel card) => null;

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

  /// 카드 상세 다이얼로그용 아트워크 위젯 빌더
  ///
  /// 전신 일러스트가 있는 카드는 전체 영역에 선명하게 출력하고,
  /// 정사각형 아이콘(`*_icon.*`)만 존재하는 카드는 직업×속성 고해상도 배경 위에
  /// 중앙 액자 프레임(`146×146`)으로 아이콘을 배치하여 저해상도 깨짐을 방지합니다.
  static Widget buildCardDetailArtImage(CardModel card) {
    if (!isIconOnlyCard(card)) {
      return buildCardArtImage(card);
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          representativeArtPath(card),
          fit: BoxFit.cover,
        ),
        ColoredBox(color: Colors.black.withValues(alpha: 0.52)),
        Center(
          child: Container(
            width: 146,
            height: 146,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Colors.amberAccent.withValues(alpha: 0.9),
                width: 2.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.7),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.asset(
                cardArtPath(card),
                fit: BoxFit.cover,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
