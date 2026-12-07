import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/card_model.dart';

/// 전투 이펙트 종류 (롤백 토글 및 보스 반격 폴백용)
enum CombatVfxKind {
  attackFire,
  attackWind,
  attackWater,
  defense,
  heal,
  bossStrike,
}

/// 원작 6종 모션 분류 (약물리 / 강물리 / 일반마법 / SP마법 / 지원방어 / 방해디버프 / 치유)
enum CombatMotionType {
  /// 기본/보스 폴백
  standardVfx,

  /// [영상1] 물리 데미지 약공격 (차징 섬광 -> 단일 참격 -> Physical!!)
  physicalLight,

  /// [확장] 물리 강공격 (대형 X자 쌍검격 + 강진동 -> Physical!!)
  physicalHeavy,

  /// [영상6] 일반 마법 공격 (회전 이중 마법진 -> 속성 폭발 -> Magic!!)
  magicLight,

  /// [영상2] SP / 고코스트 마법 공격 (홀로그램 카드 소환 -> 방사형 대폭발 + 빔 -> Magic!!)
  magicHeavySp,

  /// [영상3] 지원/방어 (청록 육각 마법진 -> 수직 방어 빛기둥 -> Guard!!)
  supportBuff,

  /// [영상4] 방해/약화 (암전 포커스 링 -> 자색 마력탄 집중 타격 -> 연기 -> Debuff!!)
  debuff,

  /// [영상5] 치유 (치유 링 -> 에메랄드·백색 치유 빛기둥 -> Heal!!)
  heal,

  /// [영상7] 치유 SP (번개 수렴 성광 + 회전 황금·녹색 링 + 치유 깃털 + 대광채 -> Heal!!)
  healSp,
}

/// 원작 스타일 전투 VFX 캔버스 페인터
class CombatVfxPainter extends CustomPainter {
  /// 오류 발생 시 즉시 이전 연출로 복귀할 수 있는 롤백 토글 플래그
  static const bool enableEnhancedMotions = true;
  static const bool enablePhysicalLightMotion = true;

  final CombatVfxKind kind;
  final double progress;
  final Offset origin;
  final Offset castOrigin;
  final CombatMotionType motionType;
  final CardAttribute attribute;

  const CombatVfxPainter({
    required this.kind,
    required this.progress,
    required this.origin,
    this.castOrigin = const Offset(260, 434),
    this.motionType = CombatMotionType.standardVfx,
    this.attribute = CardAttribute.fire,
  });

  /// 카드의 직업 · 코스트 · 레어도 · 효과 문구에 맞춰 7종 모션 자동 분류
  static CombatMotionType resolveMotionType(CardModel card) {
    if (!enableEnhancedMotions) {
      return CombatMotionType.standardVfx;
    }

    // 1. 공용/순수 디버프(방해) 카드
    if (card.isCommon ||
        (card.effect.contains('약화') && !card.effect.contains('대미지'))) {
      return CombatMotionType.debuff;
    }

    // 2. 부호(방어/지원) 카드
    if (card.isDefenseCard ||
        card.effect.contains('방어막') ||
        card.effect.contains('방어')) {
      return CombatMotionType.supportBuff;
    }

    // 3. 가희(치유) 카드
    if (card.isHealCard || card.effect.contains('치유') || card.effect.contains('회복')) {
      final isSp = card.cost >= 4 || card.rarity == 'UR';
      return isSp ? CombatMotionType.healSp : CombatMotionType.heal;
    }

    // 4. 마법 공격 (도적 마법 / 마법검 등)
    final isMagicAttack =
        card.effect.contains('마법') || (card.job == JobClass.thief && !card.effect.contains('물리'));
    if (isMagicAttack) {
      final isSp = card.cost >= 4 || card.rarity == 'UR';
      return isSp ? CombatMotionType.magicHeavySp : CombatMotionType.magicLight;
    }

    // 5. 물리 공격 (용병 / 도적 물리)
    final isHeavyPhys = card.cost >= 4 || card.rarity == 'UR';
    if (!isHeavyPhys) {
      return enablePhysicalLightMotion
          ? CombatMotionType.physicalLight
          : CombatMotionType.standardVfx;
    }
    return CombatMotionType.physicalHeavy;
  }

  /// 모션 타입별 원작 콜아웃 문구 ('Physical!!', 'Magic!!' 등)
  static String? calloutLabelForMotion(CombatMotionType type) {
    switch (type) {
      case CombatMotionType.physicalLight:
      case CombatMotionType.physicalHeavy:
        return 'Physical!!';
      case CombatMotionType.magicLight:
      case CombatMotionType.magicHeavySp:
        return 'Magic!!';
      case CombatMotionType.supportBuff:
        return 'Guard!!';
      case CombatMotionType.debuff:
        return 'Debuff!!';
      case CombatMotionType.heal:
      case CombatMotionType.healSp:
        return 'Heal!!';
      case CombatMotionType.standardVfx:
        return null;
    }
  }

  static CombatVfxKind fromCard(CardModel card) {
    if (card.isDefenseCard) return CombatVfxKind.defense;
    if (card.isHealCard) return CombatVfxKind.heal;
    switch (card.attribute) {
      case CardAttribute.fire:
      case CardAttribute.light:
        return CombatVfxKind.attackFire;
      case CardAttribute.wind:
        return CombatVfxKind.attackWind;
      case CardAttribute.water:
      case CardAttribute.dark:
        return CombatVfxKind.attackWater;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.0 || progress >= 1.0) return;

    if (kind != CombatVfxKind.bossStrike &&
        motionType != CombatMotionType.standardVfx) {
      switch (motionType) {
        case CombatMotionType.physicalLight:
          _paintPhysicalLightSequence(canvas);
          return;
        case CombatMotionType.physicalHeavy:
          _paintPhysicalHeavySequence(canvas, size);
          return;
        case CombatMotionType.magicLight:
          _paintMagicLightSequence(canvas);
          return;
        case CombatMotionType.magicHeavySp:
          _paintMagicHeavySpSequence(canvas, size);
          return;
        case CombatMotionType.supportBuff:
          _paintSupportBuffSequence(canvas, size);
          return;
        case CombatMotionType.debuff:
          _paintDebuffSequence(canvas, size);
          return;
        case CombatMotionType.heal:
          _paintHealSequence(canvas, size);
          return;
        case CombatMotionType.healSp:
          _paintHealSpSequence(canvas, size);
          return;
        case CombatMotionType.standardVfx:
          break;
      }
    }

    final fade = (1.0 - progress).clamp(0.0, 1.0);
    final radius = 40.0 + progress * 150.0;

    switch (kind) {
      case CombatVfxKind.attackFire:
        _paintBurstAndSlash(
          canvas,
          origin,
          radius,
          fade,
          Colors.deepOrangeAccent,
          Colors.amberAccent,
        );
        break;
      case CombatVfxKind.attackWind:
        _paintWindGale(canvas, origin, radius, fade);
        break;
      case CombatVfxKind.attackWater:
        _paintFrostWave(canvas, origin, radius, fade);
        break;
      case CombatVfxKind.defense:
        _paintBarrier(canvas, origin, radius, fade);
        break;
      case CombatVfxKind.heal:
        _paintHealParticles(canvas, origin, radius, fade);
        break;
      case CombatVfxKind.bossStrike:
        _paintBossShockwave(canvas, origin, radius * 1.4, fade);
        break;
    }
  }

  // -------------------------------------------------------------------------
  // [영상1] 물리 약공격
  // -------------------------------------------------------------------------
  void _paintPhysicalLightSequence(Canvas canvas) {
    final attrGlow = _attributeGlowColor(attribute);

    if (progress <= 0.42) {
      final p1 = (progress / 0.42).clamp(0.0, 1.0);
      _paintStarChargeFlash(canvas, castOrigin, math.sin(p1 * math.pi), attrGlow);
    }

    if (progress >= 0.30 && progress <= 0.80) {
      final p2 = ((progress - 0.30) / 0.50).clamp(0.0, 1.0);
      _paintCrispSlashLine(
        canvas,
        origin + const Offset(12, -135),
        origin + const Offset(-12, 135),
        p2,
        attrGlow,
      );
    }

    if (progress >= 0.52) {
      final p3 = ((progress - 0.52) / 0.48).clamp(0.0, 1.0);
      _paintImpactRingAndSparks(canvas, origin, p3, attrGlow);
    }
  }

  // -------------------------------------------------------------------------
  // [영상8] 용병 물리/마법검 SP 강공: 대검 차징 -> 화염 충격파 폭발 -> 수직 대형 섬광 참격 -> 상단 폭발
  // -------------------------------------------------------------------------
  void _paintPhysicalHeavySequence(Canvas canvas, Size size) {
    final attrGlow = _attributeGlowColor(attribute);
    final secondary = _attributeSecondaryColor(attribute);

    // 1. 시전자 강공 차징 섬광
    if (progress <= 0.36) {
      final p1 = (progress / 0.36).clamp(0.0, 1.0);
      _paintStarChargeFlash(
        canvas,
        castOrigin,
        math.sin(p1 * math.pi) * 1.35,
        attrGlow,
      );
    }

    // 2. 타겟 지면 충격파 링 + 반구형 화염/속성 폭발 + 비산 파편 (영상8 0:04)
    if (progress >= 0.24 && progress <= 0.78) {
      final p2 = ((progress - 0.24) / 0.54).clamp(0.0, 1.0);
      final fade = (1.0 - (p2 - 0.55).clamp(0.0, 0.45) / 0.45).clamp(0.0, 1.0);
      final domeR = 55.0 + p2 * 145.0;

      // 타원형 지면 이중 충격파
      canvas.save();
      canvas.translate(origin.dx, origin.dy + 42);
      canvas.scale(1.0, 0.35);
      canvas.drawCircle(
        Offset.zero,
        domeR * 1.4,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9.0 * fade
          ..color = const Color(0xFFFFD8C8).withValues(alpha: 0.85 * fade),
      );
      canvas.drawCircle(
        Offset.zero,
        domeR * 1.05,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.0 * fade
          ..color = attrGlow.withValues(alpha: 0.9 * fade),
      );
      canvas.restore();

      // 중심 폭발 화구
      canvas.drawCircle(
        origin,
        domeR * 0.88,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: 0.95 * fade),
              secondary.withValues(alpha: 0.85 * fade),
              attrGlow.withValues(alpha: 0.55 * fade),
              Colors.transparent,
            ],
          ).createShader(Rect.fromCircle(center: origin, radius: domeR)),
      );

      // 비산하는 암석/불티 파편
      final rockPaint = Paint()..color = const Color(0xFF2B1810).withValues(alpha: 0.85 * fade);
      for (var i = 0; i < 6; i++) {
        final ang = -math.pi * 0.85 + i * 0.32;
        final dist = 48.0 + p2 * 130.0;
        canvas.drawCircle(
          origin.translate(math.cos(ang) * dist, math.sin(ang) * dist),
          4.5 * fade + 2.0,
          rockPaint,
        );
      }
    }

    // 3. 타겟 중앙 수직 대형 블레이드 섬광 기둥 + 상단 폭발 섬광 (영상8 0:05~0:06)
    if (progress >= 0.42) {
      final p3 = ((progress - 0.42) / 0.58).clamp(0.0, 1.0);
      final beamFade = p3 < 0.25
          ? (p3 / 0.25)
          : (1.0 - (p3 - 0.25) / 0.75).clamp(0.0, 1.0);

      // 수직 관통 거대 검기 기둥
      _paintVerticalLightPillar(
        canvas,
        centerX: origin.dx,
        canvasHeight: size.height,
        width: 44.0 * beamFade + 8.0,
        fade: beamFade,
        outerColor: attrGlow,
        innerColor: Colors.white,
      );

      // 상단 작열 폭발 (영상8 0:06)
      final burstOrigin = origin.translate(0, -105);
      _paintStarChargeFlash(canvas, burstOrigin, beamFade * 1.5, secondary);
      _paintImpactRingAndSparks(canvas, origin, p3, attrGlow, scale: 1.35);
    }
  }

  // -------------------------------------------------------------------------
  // [영상6] 일반 마법 공격: 회전 이중 마법진 -> 마력 탄환 -> 속성 폭발
  // -------------------------------------------------------------------------
  void _paintMagicLightSequence(Canvas canvas) {
    final attrGlow = _attributeGlowColor(attribute);
    final secondary = _attributeSecondaryColor(attribute);

    // 1. 시전자 이중 원근 마법진 + 중앙 빛구체
    if (progress <= 0.54) {
      final p1 = (progress / 0.54).clamp(0.0, 1.0);
      final fade = p1 < 0.72 ? (p1 / 0.22).clamp(0.0, 1.0) : (1.0 - (p1 - 0.72) / 0.28).clamp(0.0, 1.0);
      _paintTiltedMagicCircle(
        canvas,
        castOrigin,
        radius: 64.0 + 18.0 * p1,
        rotation: p1 * math.pi * 1.4,
        fade: fade,
        primaryColor: attrGlow,
        secondaryColor: secondary,
      );

      // 중앙 응축 빛 구체
      canvas.drawCircle(
        castOrigin,
        16 * fade + 4,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: 0.95 * fade),
              secondary.withValues(alpha: 0.8 * fade),
              Colors.transparent,
            ],
          ).createShader(Rect.fromCircle(center: castOrigin, radius: 26)),
      );
    }

    // 2. 시전자 -> 타겟 속성 마력탄 발사 궤적
    if (progress >= 0.34 && progress <= 0.68) {
      final p2 = ((progress - 0.34) / 0.34).clamp(0.0, 1.0);
      final head = Offset.lerp(castOrigin, origin, Curves.easeInOut.transform(p2))!;
      final tail = Offset.lerp(castOrigin, origin, (p2 - 0.28).clamp(0.0, 1.0))!;
      canvas.drawLine(
        tail,
        head,
        Paint()
          ..color = attrGlow.withValues(alpha: 0.85)
          ..strokeWidth = 11
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
      canvas.drawLine(
        tail,
        head,
        Paint()
          ..color = Colors.white
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(
        head,
        14,
        Paint()
          ..color = secondary.withValues(alpha: 0.92)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }

    // 3. 타겟 마법 폭발 + 불티
    if (progress >= 0.52) {
      final p3 = ((progress - 0.52) / 0.48).clamp(0.0, 1.0);
      final fade = (1.0 - p3).clamp(0.0, 1.0);
      final blastR = 32.0 + p3 * 135.0;

      canvas.drawCircle(
        origin,
        blastR,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: 0.9 * fade),
              secondary.withValues(alpha: 0.72 * fade),
              attrGlow.withValues(alpha: 0.45 * fade),
              Colors.transparent,
            ],
          ).createShader(Rect.fromCircle(center: origin, radius: blastR)),
      );
      _paintImpactRingAndSparks(canvas, origin, p3, secondary, scale: 1.05);
    }
  }

  // -------------------------------------------------------------------------
  // [영상2] SP / 고코스트 마법 공격: 카드 소환 태블릿 -> 집중 광선 -> 대폭발
  // -------------------------------------------------------------------------
  void _paintMagicHeavySpSequence(Canvas canvas, Size size) {
    final attrGlow = _attributeGlowColor(attribute);
    final secondary = _attributeSecondaryColor(attribute);

    // 1. 시전자 위 황금빛 홀로그램 카드 태블릿 + 집중선
    if (progress <= 0.46) {
      final p1 = (progress / 0.46).clamp(0.0, 1.0);
      final fade = p1 < 0.75 ? (p1 / 0.25).clamp(0.0, 1.0) : (1.0 - (p1 - 0.75) / 0.25).clamp(0.0, 1.0);

      _paintTiltedMagicCircle(
        canvas,
        castOrigin,
        radius: 78.0 + 16.0 * p1,
        rotation: -p1 * math.pi * 1.6,
        fade: fade,
        primaryColor: attrGlow,
        secondaryColor: Colors.amberAccent,
      );

      // 떠오르는 홀로그램 카드 직사각형
      final cardCenter = castOrigin.translate(22, -26 - 14 * math.sin(p1 * math.pi));
      final rect = Rect.fromCenter(center: cardCenter, width: 34, height: 46);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.9 * fade),
              secondary.withValues(alpha: 0.85 * fade),
              attrGlow.withValues(alpha: 0.75 * fade),
            ],
          ).createShader(rect)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawRect(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..color = Colors.white.withValues(alpha: 0.95 * fade),
      );

      // 화면 사방 집중선
      final rayPaint = Paint()
        ..color = secondary.withValues(alpha: 0.65 * fade)
        ..strokeWidth = 2.2;
      for (var i = 0; i < 8; i++) {
        final ang = i * math.pi / 4 + 0.2;
        canvas.drawLine(
          castOrigin.translate(math.cos(ang) * 42, math.sin(ang) * 42),
          castOrigin.translate(math.cos(ang) * 185, math.sin(ang) * 185),
          rayPaint,
        );
      }
    }

    // 2. 쌍광선 빔 + 대형 방사형 화염/속성 폭발
    if (progress >= 0.36 && progress <= 0.82) {
      final p2 = ((progress - 0.36) / 0.46).clamp(0.0, 1.0);
      final fade = (1.0 - (p2 - 0.55).clamp(0.0, 0.45) / 0.45).clamp(0.0, 1.0);

      for (final dy in const [-18.0, 18.0]) {
        final start = castOrigin.translate(0, dy);
        final end = origin.translate(0, dy * 0.4);
        canvas.drawLine(
          start,
          end,
          Paint()
            ..color = attrGlow.withValues(alpha: 0.75 * fade)
            ..strokeWidth = 18 * fade
            ..strokeCap = StrokeCap.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
        );
        canvas.drawLine(
          start,
          end,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.92 * fade)
            ..strokeWidth = 6 * fade
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    // 3. 피격 대폭발 섬광 + 다발성 불꽃/파동
    if (progress >= 0.48) {
      final p3 = ((progress - 0.48) / 0.52).clamp(0.0, 1.0);
      final fade = (1.0 - p3).clamp(0.0, 1.0);
      final hugeR = 45.0 + p3 * 195.0;

      // 전면 짧은 플래시 오버레이
      if (p3 < 0.22) {
        canvas.drawRect(
          Offset.zero & size,
          Paint()..color = secondary.withValues(alpha: 0.18 * (1 - p3 / 0.22)),
        );
      }

      canvas.drawCircle(
        origin,
        hugeR,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: 0.95 * fade),
              secondary.withValues(alpha: 0.8 * fade),
              attrGlow.withValues(alpha: 0.5 * fade),
              Colors.transparent,
            ],
          ).createShader(Rect.fromCircle(center: origin, radius: hugeR)),
      );
      _paintStarChargeFlash(canvas, origin, fade * 1.45, secondary);
      _paintImpactRingAndSparks(canvas, origin, p3, attrGlow, scale: 1.45);
    }
  }

  // -------------------------------------------------------------------------
  // [영상3] 지원/방어: 로열블루 육각 방어 결계 + 다중 쉴드 링
  // -------------------------------------------------------------------------
  void _paintSupportBuffSequence(Canvas canvas, Size size) {
    const shieldBlue = Color(0xFF2979FF);
    const shieldCyan = Color(0xFF80D8FF);

    final ringFade = progress < 0.72
        ? (progress / 0.2).clamp(0.0, 1.0)
        : (1.0 - (progress - 0.72) / 0.28).clamp(0.0, 1.0);

    // 1. 발밑 파란 마법진
    _paintTiltedMagicCircle(
      canvas,
      castOrigin.translate(0, 22),
      radius: 74.0,
      rotation: progress * math.pi * 1.2,
      fade: ringFade,
      primaryColor: shieldBlue,
      secondaryColor: shieldCyan,
    );

    // 2. 상승하는 수직 청색 방어 빔 (코어까지 푸른빛 유지)
    if (progress >= 0.16) {
      final p2 = ((progress - 0.16) / 0.84).clamp(0.0, 1.0);
      final pillarFade = p2 < 0.25
          ? (p2 / 0.25)
          : (1.0 - ((p2 - 0.25) / 0.75)).clamp(0.0, 1.0);
      _paintVerticalLightPillar(
        canvas,
        centerX: castOrigin.dx,
        canvasHeight: size.height,
        width: 48.0,
        fade: pillarFade * 0.85,
        outerColor: shieldBlue,
        innerColor: shieldCyan,
      );
    }

    // 3. 정육각형 방어 방패 와이어프레임 (부호 아이덴티티 강조)
    final hexR = 46.0 + progress * 34.0;
    final hexPath = Path();
    for (var i = 0; i < 6; i++) {
      final ang = i * (math.pi / 3) - math.pi / 2;
      final pt = castOrigin.translate(math.cos(ang) * hexR, math.sin(ang) * hexR);
      if (i == 0) {
        hexPath.moveTo(pt.dx, pt.dy);
      } else {
        hexPath.lineTo(pt.dx, pt.dy);
      }
    }
    hexPath.close();
    canvas.drawPath(
      hexPath,
      Paint()..color = shieldBlue.withValues(alpha: 0.22 * ringFade),
    );
    canvas.drawPath(
      hexPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5 * ringFade
        ..color = shieldCyan.withValues(alpha: 0.92 * ringFade),
    );
  }

  // -------------------------------------------------------------------------
  // [영상4] 방해(디버프): 집중 링 + 자색 마력탄 집중 타격 + 암전 연기
  // -------------------------------------------------------------------------
  void _paintDebuffSequence(Canvas canvas, Size size) {
    const purpleMain = Color(0xFFD654FF);
    const purpleDark = Color(0xFF47126B);

    // 1. 타겟 수렴 포커스 링 & 암전 비네트
    if (progress <= 0.45) {
      final p1 = (progress / 0.45).clamp(0.0, 1.0);
      final fade = math.sin(p1 * math.pi).clamp(0.0, 1.0);
      final shrinkR = 165.0 - p1 * 110.0;
      canvas.drawCircle(
        origin,
        shrinkR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10.0 * fade + 2.0
          ..color = purpleDark.withValues(alpha: 0.72 * fade),
      );
      canvas.drawCircle(
        origin,
        shrinkR * 0.82,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0
          ..color = purpleMain.withValues(alpha: 0.85 * fade),
      );
    }

    // 2. 다수의 자색 마력탄이 주변에서 타겟으로 꽂히는 연출 (영상4 0:03)
    if (progress >= 0.24 && progress <= 0.76) {
      final p2 = ((progress - 0.24) / 0.52).clamp(0.0, 1.0);
      const angles = [-2.4, -1.6, -0.7, 0.5, 2.2];
      for (var i = 0; i < angles.length; i++) {
        final start = origin.translate(
          math.cos(angles[i]) * 185,
          math.sin(angles[i]) * 150,
        );
        final pos = Offset.lerp(start, origin, Curves.easeInQuad.transform(p2))!;
        final tail = Offset.lerp(start, origin, (p2 - 0.22).clamp(0.0, 1.0))!;
        canvas.drawLine(
          tail,
          pos,
          Paint()
            ..color = purpleMain.withValues(alpha: 0.85)
            ..strokeWidth = 9
            ..strokeCap = StrokeCap.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
        );
        canvas.drawCircle(pos, 7.5, Paint()..color = Colors.white);
      }
    }

    // 3. 약화 저주 연기 & 파동 (영상4 0:04)
    if (progress >= 0.54) {
      final p3 = ((progress - 0.54) / 0.46).clamp(0.0, 1.0);
      final fade = (1.0 - p3).clamp(0.0, 1.0);
      for (var i = 0; i < 5; i++) {
        final ang = i * (math.pi * 2 / 5) + p3 * 1.1;
        final drift = 24.0 + p3 * 64.0;
        canvas.drawCircle(
          origin.translate(math.cos(ang) * drift, math.sin(ang) * drift - p3 * 18),
          16.0 * fade + 6.0,
          Paint()
            ..color = purpleDark.withValues(alpha: 0.55 * fade)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
        );
      }
      _paintImpactRingAndSparks(canvas, origin, p3, purpleMain, scale: 0.95);
    }
  }

  // -------------------------------------------------------------------------
  // [영상5] 치유: 선명한 에메랄드 초록 치유 오라 + 파티 치유 빛기둥 + '+' 십자 힐 입자
  // -------------------------------------------------------------------------
  void _paintHealSequence(Canvas canvas, Size size) {
    const healDeepGreen = Color(0xFF00C853);
    const healBrightGreen = Color(0xFF69F0AE);
    const healSoftCore = Color(0xFFD8FFE6);

    final auraFade = progress < 0.72
        ? (progress / 0.18).clamp(0.0, 1.0)
        : (1.0 - (progress - 0.72) / 0.28).clamp(0.0, 1.0);

    // 1. 아군 전체 컬럼(좌측 영역)에 번지는 선명한 초록색 치유 오라 베일
    final partyHealRect = Rect.fromLTWH(0, 0, 340, size.height);
    canvas.drawRect(
      partyHealRect,
      Paint()
        ..shader = LinearGradient(
          colors: [
            healDeepGreen.withValues(alpha: 0.34 * auraFade),
            healBrightGreen.withValues(alpha: 0.22 * auraFade),
            Colors.transparent,
          ],
        ).createShader(partyHealRect),
    );

    // 2. 시전자 위치 초록색 방사형 치유 글로우 & 이중 녹색 링
    final haloR = 88.0 + progress * 65.0;
    canvas.drawCircle(
      castOrigin,
      haloR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            healSoftCore.withValues(alpha: 0.85 * auraFade),
            healBrightGreen.withValues(alpha: 0.68 * auraFade),
            healDeepGreen.withValues(alpha: 0.32 * auraFade),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: castOrigin, radius: haloR)),
    );

    _paintVerticalLightPillar(
      canvas,
      centerX: 118,
      canvasHeight: size.height,
      width: 210.0,
      fade: auraFade * 0.75,
      outerColor: healDeepGreen,
      innerColor: healBrightGreen,
    );

    // 3. 피어오르는 초록색 십자('+') 힐 심볼 & 치유 빛방울 (시전자 + 전체 아군 슬롯)
    final crossPaint = Paint()
      ..color = healSoftCore.withValues(alpha: 0.96 * auraFade)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    final crossGlowPaint = Paint()
      ..color = healDeepGreen.withValues(alpha: 0.85 * auraFade)
      ..strokeWidth = 7.0
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

    const crossAnchors = [
      Offset(70, 120),
      Offset(150, 210),
      Offset(95, 310),
      Offset(250, 420),
      Offset(130, 560),
      Offset(280, 260),
    ];
    for (var i = 0; i < crossAnchors.length; i++) {
      final base = crossAnchors[i];
      final riseY = base.dy - progress * (90.0 + (i % 3) * 28.0);
      final center = Offset(base.dx + (i.isEven ? 6.0 : -6.0) * progress, riseY);
      final arm = 10.0 + (i % 2) * 3.0;

      // 녹색 발광 십자(+) 외곽 + 밝은 중심선
      canvas.drawLine(center.translate(-arm, 0), center.translate(arm, 0), crossGlowPaint);
      canvas.drawLine(center.translate(0, -arm), center.translate(0, arm), crossGlowPaint);
      canvas.drawLine(center.translate(-arm, 0), center.translate(arm, 0), crossPaint);
      canvas.drawLine(center.translate(0, -arm), center.translate(0, arm), crossPaint);
    }
  }

  // -------------------------------------------------------------------------
  // [영상7] 치유 SP (가희 고코스트): 에메랄드 성광 수렴 -> 회전 황금·녹색 링 -> 날아오르는 치유 깃털 & 대광채
  // -------------------------------------------------------------------------
  void _paintHealSpSequence(Canvas canvas, Size size) {
    const healDeepGreen = Color(0xFF00C853);
    const healBrightGreen = Color(0xFF69F0AE);
    const goldRing = Color(0xFFFFD54F);

    // 1. 기본 초록 치유 오라 베일 공유
    _paintHealSequence(canvas, size);

    // 2. 상공 에메랄드-시안 번개 수렴 성광 (영상7 0:03)
    if (progress <= 0.48) {
      final p1 = (progress / 0.48).clamp(0.0, 1.0);
      final fade = math.sin(p1 * math.pi).clamp(0.0, 1.0);
      final skyStar = Offset(castOrigin.dx + 18, math.max(95.0, castOrigin.dy - 110));

      final arcPaint = Paint()
        ..color = healBrightGreen.withValues(alpha: 0.9 * fade)
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
      for (var i = 0; i < 6; i++) {
        final baseX = (i - 2.5) * 68.0 + castOrigin.dx;
        final midPt = Offset(
          (baseX + skyStar.dx) * 0.5 + (i.isEven ? 18 : -18),
          skyStar.dy + 55,
        );
        final path = Path()
          ..moveTo(baseX, skyStar.dy + 135)
          ..lineTo(midPt.dx, midPt.dy)
          ..lineTo(skyStar.dx, skyStar.dy);
        canvas.drawPath(
          path,
          arcPaint..style = PaintingStyle.stroke,
        );
      }
      _paintStarChargeFlash(canvas, skyStar, fade * 1.15, healBrightGreen);
    }

    // 3. 회전하는 황금·에메랄드 링 + 쏟아지는 치유 대광채 & 깃털 (영상7 0:04~0:06)
    if (progress >= 0.30) {
      final p2 = ((progress - 0.30) / 0.70).clamp(0.0, 1.0);
      final fade = p2 < 0.25 ? (p2 / 0.25) : (1.0 - (p2 - 0.25) / 0.75).clamp(0.0, 1.0);

      // 지면 황금-에메랄드 동심 링
      _paintTiltedMagicCircle(
        canvas,
        Offset(155, castOrigin.dy + 20),
        radius: 118.0 + p2 * 35.0,
        rotation: p2 * math.pi * 1.5,
        fade: fade,
        primaryColor: goldRing,
        secondaryColor: healDeepGreen,
      );

      // 중앙 눈부신 치유 황금-초록 빛기둥
      _paintVerticalLightPillar(
        canvas,
        centerX: 165,
        canvasHeight: size.height,
        width: 145.0,
        fade: fade * 0.9,
        outerColor: goldRing,
        innerColor: healBrightGreen,
      );

      // 휘날리는 하얀/금빛 치유 깃털
      final featherPaint = Paint()..color = Colors.white.withValues(alpha: 0.94 * fade);
      final featherGlow = Paint()
        ..color = goldRing.withValues(alpha: 0.55 * fade)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
      for (var i = 0; i < 6; i++) {
        final angle = i * (math.pi / 3) + p2 * 2.2;
        final dist = 42.0 + p2 * 125.0;
        final fPos = castOrigin.translate(
          math.cos(angle) * dist,
          math.sin(angle) * dist * 0.65 - p2 * 35.0,
        );
        canvas.save();
        canvas.translate(fPos.dx, fPos.dy);
        canvas.rotate(angle + 0.6);
        final rect = Rect.fromCenter(center: Offset.zero, width: 16, height: 6);
        canvas.drawOval(rect, featherGlow);
        canvas.drawOval(rect, featherPaint);
        canvas.restore();
      }
    }
  }

  // -------------------------------------------------------------------------
  // 공용 프리미티브 페인터 헬퍼
  // -------------------------------------------------------------------------
  void _paintTiltedMagicCircle(
    Canvas canvas,
    Offset center, {
    required double radius,
    required double rotation,
    required double fade,
    required Color primaryColor,
    required Color secondaryColor,
  }) {
    if (fade <= 0.01) return;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(1.0, 0.42); // 원근 기울기
    canvas.rotate(rotation);

    final outerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..color = primaryColor.withValues(alpha: 0.92 * fade);
    final innerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..color = secondaryColor.withValues(alpha: 0.88 * fade);

    canvas.drawCircle(Offset.zero, radius, outerPaint);
    canvas.drawCircle(Offset.zero, radius * 0.74, innerPaint);

    // 원주 위 룬 마디선 + 육각 별 문양
    for (var i = 0; i < 6; i++) {
      final a1 = i * math.pi / 3;
      final a2 = ((i + 2) % 6) * math.pi / 3;
      canvas.drawLine(
        Offset(math.cos(a1) * radius * 0.74, math.sin(a1) * radius * 0.74),
        Offset(math.cos(a2) * radius * 0.74, math.sin(a2) * radius * 0.74),
        innerPaint,
      );
      canvas.drawLine(
        Offset(math.cos(a1) * radius * 0.74, math.sin(a1) * radius * 0.74),
        Offset(math.cos(a1) * radius, math.sin(a1) * radius),
        outerPaint,
      );
    }

    canvas.restore();
  }

  void _paintVerticalLightPillar(
    Canvas canvas, {
    required double centerX,
    required double canvasHeight,
    required double width,
    required double fade,
    required Color outerColor,
    required Color innerColor,
  }) {
    if (fade <= 0.01) return;
    final outerRect = Rect.fromLTWH(centerX - width / 2, 0, width, canvasHeight);
    canvas.drawRect(
      outerRect,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.transparent,
            outerColor.withValues(alpha: 0.75 * fade),
            innerColor.withValues(alpha: 0.95 * fade),
            outerColor.withValues(alpha: 0.75 * fade),
            Colors.transparent,
          ],
          stops: const [0.0, 0.28, 0.5, 0.72, 1.0],
        ).createShader(outerRect),
    );
  }

  void _paintStarChargeFlash(
    Canvas canvas,
    Offset center,
    double intensity,
    Color attrGlow,
  ) {
    if (intensity <= 0.01) return;

    canvas.drawCircle(
      center,
      28 * intensity,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.95 * intensity),
            const Color(0xFFB5ECFF).withValues(alpha: 0.75 * intensity),
            attrGlow.withValues(alpha: 0.25 * intensity),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: center, radius: 34 * intensity)),
    );

    final rayPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.92 * intensity)
      ..strokeCap = StrokeCap.round;
    final outerRayPaint = Paint()
      ..color = const Color(0xFF9BE6FF).withValues(alpha: 0.65 * intensity)
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < 10; i++) {
      final angle = (i * math.pi / 5) + 0.18;
      final length = (i.isEven ? 64.0 : 42.0) * intensity;
      final pEnd = center.translate(
        math.cos(angle) * length,
        math.sin(angle) * length,
      );
      canvas.drawLine(
        center,
        pEnd,
        outerRayPaint..strokeWidth = (i.isEven ? 4.5 : 3.0) * intensity,
      );
      canvas.drawLine(
        center,
        pEnd,
        rayPaint..strokeWidth = (i.isEven ? 2.0 : 1.3) * intensity,
      );
    }
  }

  void _paintCrispSlashLine(
    Canvas canvas,
    Offset start,
    Offset end,
    double p,
    Color attrGlow, {
    double widthScale = 1.0,
  }) {
    final sweep = (p / 0.35).clamp(0.0, 1.0);
    final fade = p < 0.35 ? 1.0 : (1.0 - (p - 0.35) / 0.65).clamp(0.0, 1.0);
    final currentEnd = Offset.lerp(
      start,
      end,
      Curves.easeOutCubic.transform(sweep),
    )!;

    canvas.drawLine(
      start,
      currentEnd,
      Paint()
        ..color = attrGlow.withValues(alpha: 0.72 * fade)
        ..strokeWidth = (14.0 * fade + 2.0) * widthScale
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    canvas.drawLine(
      start,
      currentEnd,
      Paint()
        ..color = const Color(0xFFFFD4DC).withValues(alpha: 0.85 * fade)
        ..strokeWidth = (7.5 * fade + 1.0) * widthScale
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      start,
      currentEnd,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.98 * fade)
        ..strokeWidth = (3.2 * fade + 0.6) * widthScale
        ..strokeCap = StrokeCap.round,
    );
  }

  void _paintImpactRingAndSparks(
    Canvas canvas,
    Offset center,
    double p,
    Color attrGlow, {
    double scale = 1.0,
  }) {
    final fade = (1.0 - p).clamp(0.0, 1.0);
    final ringRadius = (26.0 + p * 125.0) * scale;

    canvas.drawCircle(
      center,
      ringRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.5 * fade + 1.0
        ..color = attrGlow.withValues(alpha: 0.78 * fade),
    );
    canvas.drawCircle(
      center,
      ringRadius * 0.65,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5 * fade + 0.5
        ..color = Colors.white.withValues(alpha: 0.85 * fade),
    );

    final sparkPaint = Paint()
      ..color = attrGlow.withValues(alpha: 0.9 * fade)
      ..strokeWidth = 2.6 * fade + 0.6
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 6; i++) {
      final angle = (i * math.pi / 3) + 0.35;
      final d1 = (22.0 + p * 65.0) * scale;
      final d2 = (38.0 + p * 98.0) * scale;
      canvas.drawLine(
        center.translate(math.cos(angle) * d1, math.sin(angle) * d1),
        center.translate(math.cos(angle) * d2, math.sin(angle) * d2),
        sparkPaint,
      );
    }
  }

  Color _attributeGlowColor(CardAttribute attr) {
    switch (attr) {
      case CardAttribute.fire:
        return const Color(0xFFFF4B4B);
      case CardAttribute.wind:
        return const Color(0xFF42F58D);
      case CardAttribute.water:
        return const Color(0xFF39C5FF);
      case CardAttribute.light:
        return const Color(0xFFFFD54F);
      case CardAttribute.dark:
        return const Color(0xFFB388FF);
    }
  }

  Color _attributeSecondaryColor(CardAttribute attr) {
    switch (attr) {
      case CardAttribute.fire:
        return const Color(0xFFFFB74D);
      case CardAttribute.wind:
        return const Color(0xFFB9F6CA);
      case CardAttribute.water:
        return const Color(0xFF80D8FF);
      case CardAttribute.light:
        return const Color(0xFFFFF59D);
      case CardAttribute.dark:
        return const Color(0xFFE1BEE7);
    }
  }

  void _paintBurstAndSlash(
    Canvas canvas,
    Offset c,
    double r,
    double fade,
    Color outer,
    Color inner,
  ) {
    canvas.drawCircle(
      c,
      r * 0.7,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6 * fade
        ..color = outer.withValues(alpha: 0.85 * fade),
    );
    final slashPaint = Paint()
      ..color = inner.withValues(alpha: 0.95 * fade)
      ..strokeWidth = 7 * fade
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      c.translate(-r * 0.65, -r * 0.55),
      c.translate(r * 0.65, r * 0.55),
      slashPaint,
    );
    canvas.drawLine(
      c.translate(r * 0.55, -r * 0.65),
      c.translate(-r * 0.55, r * 0.65),
      slashPaint,
    );
  }

  void _paintWindGale(Canvas canvas, Offset c, double r, double fade) {
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 6 * fade
      ..color = Colors.greenAccent.withValues(alpha: 0.9 * fade);
    for (int i = 0; i < 3; i++) {
      final startAngle = progress * 4.0 + (i * math.pi * 2 / 3);
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r * (0.45 + i * 0.15)),
        startAngle,
        math.pi * 0.75,
        false,
        arcPaint,
      );
    }
  }

  void _paintFrostWave(Canvas canvas, Offset c, double r, double fade) {
    canvas.drawCircle(
      c,
      r * 0.8,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5 * fade
        ..color = Colors.lightBlueAccent.withValues(alpha: 0.9 * fade),
    );
    final shardPaint = Paint()
      ..color = Colors.cyanAccent.withValues(alpha: 0.85 * fade)
      ..strokeWidth = 3 * fade;
    for (int i = 0; i < 8; i++) {
      final ang = i * math.pi / 4;
      canvas.drawLine(
        c.translate(math.cos(ang) * r * 0.25, math.sin(ang) * r * 0.25),
        c.translate(math.cos(ang) * r * 0.9, math.sin(ang) * r * 0.9),
        shardPaint,
      );
    }
  }

  void _paintBarrier(Canvas canvas, Offset c, double r, double fade) {
    canvas.drawCircle(
      c,
      r * 0.85,
      Paint()..color = Colors.blueAccent.withValues(alpha: 0.24 * fade),
    );
    canvas.drawCircle(
      c,
      r * 0.85,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4 * fade
        ..color = Colors.lightBlueAccent.withValues(alpha: 0.9 * fade),
    );
  }

  void _paintHealParticles(Canvas canvas, Offset c, double r, double fade) {
    final p = Paint()..color = Colors.greenAccent.withValues(alpha: 0.9 * fade);
    for (int i = -2; i <= 2; i++) {
      final x = c.dx + i * 36.0;
      final y = c.dy + 30.0 - progress * 90.0 - (i.abs() * 10);
      canvas.drawCircle(Offset(x, y), 6 * fade + 2, p);
    }
  }

  void _paintBossShockwave(Canvas canvas, Offset c, double r, double fade) {
    canvas.drawCircle(
      c,
      r,
      Paint()..color = Colors.redAccent.withValues(alpha: 0.22 * fade),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7 * fade
        ..color = Colors.red.shade400.withValues(alpha: 0.9 * fade),
    );
  }

  @override
  bool shouldRepaint(covariant CombatVfxPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.kind != kind ||
        oldDelegate.origin != origin ||
        oldDelegate.castOrigin != castOrigin ||
        oldDelegate.motionType != motionType ||
        oldDelegate.attribute != attribute;
  }
}

/// 원작 'Physical!!' / 'Magic!!' / 'Guard!!' / 'Debuff!!' / 'Heal!!' 콜아웃 배너 위젯
class CombatMotionCalloutBanner extends StatelessWidget {
  final CombatMotionType motionType;
  final double progress;

  const CombatMotionCalloutBanner({
    super.key,
    required this.motionType,
    required this.progress,
  });

  List<Color> _gradientColors() {
    switch (motionType) {
      case CombatMotionType.physicalLight:
      case CombatMotionType.physicalHeavy:
        return const [Color(0xFFFFE57B), Color(0xFFFF7A18), Color(0xFFCC2B05)];
      case CombatMotionType.magicLight:
      case CombatMotionType.magicHeavySp:
        return const [Color(0xFFE0FFFF), Color(0xFF3CD2FF), Color(0xFF005FC7)];
      case CombatMotionType.supportBuff:
        return const [Color(0xFFE3F9FF), Color(0xFF54C7FF), Color(0xFF155AA8)];
      case CombatMotionType.debuff:
        return const [Color(0xFFFAD1FF), Color(0xFFD654FF), Color(0xFF6B109C)];
      case CombatMotionType.heal:
      case CombatMotionType.healSp:
        return const [Color(0xFFE8FFF2), Color(0xFF47F599), Color(0xFF0B8A49)];
      case CombatMotionType.standardVfx:
        return const [Colors.white, Colors.amber];
    }
  }

  Color _outerStrokeColor() {
    switch (motionType) {
      case CombatMotionType.physicalLight:
      case CombatMotionType.physicalHeavy:
        return const Color(0xFF4B1500);
      case CombatMotionType.magicLight:
      case CombatMotionType.magicHeavySp:
        return const Color(0xFF002452);
      case CombatMotionType.supportBuff:
        return const Color(0xFF09284F);
      case CombatMotionType.debuff:
        return const Color(0xFF31004D);
      case CombatMotionType.heal:
      case CombatMotionType.healSp:
        return const Color(0xFF023E1E);
      case CombatMotionType.standardVfx:
        return Colors.black;
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = CombatVfxPainter.calloutLabelForMotion(motionType);
    if (text == null || progress < 0.45 || progress >= 1.0) {
      return const SizedBox.shrink();
    }
    final t = ((progress - 0.45) / 0.55).clamp(0.0, 1.0);
    final scale = t < 0.28 ? 0.72 + (t / 0.28) * 0.40 : 1.12 - ((t - 0.28) * 0.14);
    final opacity = t > 0.78 ? (1.0 - (t - 0.78) / 0.22).clamp(0.0, 1.0) : 1.0;

    return Opacity(
      opacity: opacity,
      child: Transform.scale(
        scale: scale,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Text(
              text,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                letterSpacing: 0.6,
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 5.0
                  ..color = _outerStrokeColor(),
                shadows: const [
                  Shadow(blurRadius: 8, offset: Offset(0, 3)),
                ],
              ),
            ),
            Text(
              text,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                letterSpacing: 0.6,
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 2.4
                  ..color = const Color(0xFFFFF8E8),
              ),
            ),
            ShaderMask(
              shaderCallback: (bounds) => LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: _gradientColors(),
              ).createShader(bounds),
              child: Text(
                text,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 플로팅 데미지/회복/방어 수치 배지
class FloatingCombatNumber {
  final String text;
  final Color color;
  final Alignment alignment;
  final bool isWeak;

  const FloatingCombatNumber({
    required this.text,
    required this.color,
    required this.alignment,
    this.isWeak = false,
  });
}
