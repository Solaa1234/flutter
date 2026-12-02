import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/card_model.dart';

enum CombatVfxKind {
  attackFire,
  attackWind,
  attackWater,
  defense,
  heal,
  bossStrike,
}

enum CombatMotionType {
  standardVfx,

  physicalLight,

  physicalHeavy,

  magicLight,

  magicHeavySp,

  supportBuff,

  debuff,

  heal,

  healSp,
}

class CombatVfxPainter extends CustomPainter {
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

  static CombatMotionType resolveMotionType(CardModel card) {
    if (!enableEnhancedMotions) {
      return CombatMotionType.standardVfx;
    }

    if (card.isCommon ||
        (card.effect.contains('약화') && !card.effect.contains('대미지'))) {
      return CombatMotionType.debuff;
    }

    if (card.isDefenseCard ||
        card.effect.contains('방어막') ||
        card.effect.contains('방어')) {
      return CombatMotionType.supportBuff;
    }

    if (card.isHealCard || card.effect.contains('치유') || card.effect.contains('회복')) {
      final isSp = card.cost >= 4 || card.rarity == 'UR';
      return isSp ? CombatMotionType.healSp : CombatMotionType.heal;
    }

    final isMagicAttack =
        card.effect.contains('마법') || (card.job == JobClass.thief && !card.effect.contains('물리'));
    if (isMagicAttack) {
      final isSp = card.cost >= 4 || card.rarity == 'UR';
      return isSp ? CombatMotionType.magicHeavySp : CombatMotionType.magicLight;
    }

    final isHeavyPhys = card.cost >= 4 || card.rarity == 'UR';
    if (!isHeavyPhys) {
      return enablePhysicalLightMotion
          ? CombatMotionType.physicalLight
          : CombatMotionType.standardVfx;
    }
    return CombatMotionType.physicalHeavy;
  }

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
        return CombatVfxKind.attackFire;
      case CardAttribute.wind:
        return CombatVfxKind.attackWind;
      case CardAttribute.water:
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

  void _paintPhysicalHeavySequence(Canvas canvas, Size size) {
    final attrGlow = _attributeGlowColor(attribute);
    final secondary = _attributeSecondaryColor(attribute);

    if (progress <= 0.36) {
      final p1 = (progress / 0.36).clamp(0.0, 1.0);
      _paintStarChargeFlash(
        canvas,
        castOrigin,
        math.sin(p1 * math.pi) * 1.35,
        attrGlow,
      );
    }

    if (progress >= 0.24 && progress <= 0.78) {
      final p2 = ((progress - 0.24) / 0.54).clamp(0.0, 1.0);
      final fade = (1.0 - (p2 - 0.55).clamp(0.0, 0.45) / 0.45).clamp(0.0, 1.0);
      final domeR = 55.0 + p2 * 145.0;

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

    if (progress >= 0.42) {
      final p3 = ((progress - 0.42) / 0.58).clamp(0.0, 1.0);
      final beamFade = p3 < 0.25
          ? (p3 / 0.25)
          : (1.0 - (p3 - 0.25) / 0.75).clamp(0.0, 1.0);

      _paintVerticalLightPillar(
        canvas,
        centerX: origin.dx,
        canvasHeight: size.height,
        width: 44.0 * beamFade + 8.0,
        fade: beamFade,
        outerColor: attrGlow,
        innerColor: Colors.white,
      );

      final burstOrigin = origin.translate(0, -105);
      _paintStarChargeFlash(canvas, burstOrigin, beamFade * 1.5, secondary);
      _paintImpactRingAndSparks(canvas, origin, p3, attrGlow, scale: 1.35);
    }
  }

  void _paintMagicLightSequence(Canvas canvas) {
    final attrGlow = _attributeGlowColor(attribute);
    final secondary = _attributeSecondaryColor(attribute);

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

  void _paintMagicHeavySpSequence(Canvas canvas, Size size) {
    final attrGlow = _attributeGlowColor(attribute);
    final secondary = _attributeSecondaryColor(attribute);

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

    if (progress >= 0.48) {
      final p3 = ((progress - 0.48) / 0.52).clamp(0.0, 1.0);
      final fade = (1.0 - p3).clamp(0.0, 1.0);
      final hugeR = 45.0 + p3 * 195.0;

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

  void _paintSupportBuffSequence(Canvas canvas, Size size) {
    const shieldBlue = Color(0xFF2979FF);
    const shieldCyan = Color(0xFF80D8FF);

    final ringFade = progress < 0.72
        ? (progress / 0.2).clamp(0.0, 1.0)
        : (1.0 - (progress - 0.72) / 0.28).clamp(0.0, 1.0);

    _paintTiltedMagicCircle(
      canvas,
      castOrigin.translate(0, 22),
      radius: 74.0,
      rotation: progress * math.pi * 1.2,
      fade: ringFade,
      primaryColor: shieldBlue,
      secondaryColor: shieldCyan,
    );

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

  void _paintDebuffSequence(Canvas canvas, Size size) {
    const purpleMain = Color(0xFFD654FF);
    const purpleDark = Color(0xFF47126B);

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

  void _paintHealSequence(Canvas canvas, Size size) {
    const healDeepGreen = Color(0xFF00C853);
    const healBrightGreen = Color(0xFF69F0AE);
    const healSoftCore = Color(0xFFD8FFE6);

    final auraFade = progress < 0.72
        ? (progress / 0.18).clamp(0.0, 1.0)
        : (1.0 - (progress - 0.72) / 0.28).clamp(0.0, 1.0);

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

      canvas.drawLine(center.translate(-arm, 0), center.translate(arm, 0), crossGlowPaint);
      canvas.drawLine(center.translate(0, -arm), center.translate(0, arm), crossGlowPaint);
      canvas.drawLine(center.translate(-arm, 0), center.translate(arm, 0), crossPaint);
      canvas.drawLine(center.translate(0, -arm), center.translate(0, arm), crossPaint);
    }
  }

  void _paintHealSpSequence(Canvas canvas, Size size) {
    const healDeepGreen = Color(0xFF00C853);
    const healBrightGreen = Color(0xFF69F0AE);
    const goldRing = Color(0xFFFFD54F);

    _paintHealSequence(canvas, size);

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

    if (progress >= 0.30) {
      final p2 = ((progress - 0.30) / 0.70).clamp(0.0, 1.0);
      final fade = p2 < 0.25 ? (p2 / 0.25) : (1.0 - (p2 - 0.25) / 0.75).clamp(0.0, 1.0);

      _paintTiltedMagicCircle(
        canvas,
        Offset(155, castOrigin.dy + 20),
        radius: 118.0 + p2 * 35.0,
        rotation: p2 * math.pi * 1.5,
        fade: fade,
        primaryColor: goldRing,
        secondaryColor: healDeepGreen,
      );

      _paintVerticalLightPillar(
        canvas,
        centerX: 165,
        canvasHeight: size.height,
        width: 145.0,
        fade: fade * 0.9,
        outerColor: goldRing,
        innerColor: healBrightGreen,
      );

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
    canvas.scale(1.0, 0.42);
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
