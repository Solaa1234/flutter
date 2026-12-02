import 'package:flutter/material.dart';

import '../models/boss_model.dart';

class OltriteBossStage extends StatelessWidget {
  final BossModel boss;
  final BossPartType? highlightedPart;
  final double hitFlashProgress;
  final double knockbackDx;
  final double knockbackScale;
  final bool compact;

  const OltriteBossStage({
    super.key,
    required this.boss,
    this.highlightedPart,
    this.hitFlashProgress = 0.0,
    this.knockbackDx = 0.0,
    this.knockbackScale = 1.0,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final isHit = highlightedPart != null && hitFlashProgress > 0.0;
    final List<Color> bgColors;
    switch (boss.id) {
      case BossId.chimeraDragon:
        bgColors = const [
          Color(0xFF2B0F14),
          Color(0xFF4A181B),
          Color(0xFF7B281E),
          Color(0xFF3E1C1A),
          Color(0xFF2B1819),
          Color(0xFF1A1012),
        ];
      case BossId.windDragon:
        bgColors = const [
          Color(0xFF3E63BE),
          Color(0xFF8EC0E8),
          Color(0xFFE4EEF5),
          Color(0xFF98A959),
          Color(0xFF5D7B3B),
          Color(0xFF3F5626),
        ];
      case BossId.oltrite:
        bgColors = const [
          Color(0xFF4762BB),
          Color(0xFF9AC8E8),
          Color(0xFFDFEDF2),
          Color(0xFF8AA45B),
          Color(0xFF728E44),
          Color(0xFF4D662A),
        ];
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: bgColors,
              stops: const [0.0, 0.24, 0.36, 0.42, 0.72, 1.0],
            ),
          ),
        ),

        Positioned(
          left: compact ? 8 : 196,
          right: compact ? 8 : 140,
          top: compact ? 16 : 108,
          bottom: compact ? 16 : 210,
          child: Align(
            alignment: compact ? Alignment.center : const Alignment(-0.20, 0.0),
            child: AspectRatio(
              aspectRatio: 590 / 390,
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (rect) {
                  return const LinearGradient(
                    colors: [
                      Colors.transparent,
                      Colors.white,
                      Colors.white,
                      Colors.transparent,
                    ],
                    stops: [0.0, 0.08, 0.90, 1.0],
                  ).createShader(rect);
                },
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (rect) {
                    return const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.white,
                        Colors.white,
                        Colors.transparent,
                      ],
                      stops: [0.0, 0.05, 0.90, 1.0],
                    ).createShader(rect);
                  },
                    child: Transform.translate(
                      offset: Offset(knockbackDx, 0),
                      child: Transform.scale(
                        scale: knockbackScale,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.asset(
                              boss.artAssetPath,
                              fit: BoxFit.contain,
                            ),
                            if (!boss.isSinglePart && boss.isShieldDestroyed)
                              Align(
                                alignment: Alignment.centerRight,
                                child: FractionallySizedBox(
                                  widthFactor: 0.44,
                                  heightFactor: 1.0,
                                  child: ColoredBox(
                                    color: Colors.black.withValues(alpha: 0.48),
                                  ),
                                ),
                              ),
                            if (!boss.isSinglePart && boss.isWeaponDestroyed)
                              Align(
                                alignment: Alignment.topCenter,
                                child: FractionallySizedBox(
                                  widthFactor: 1.0,
                                  heightFactor: 0.35,
                                  child: ColoredBox(
                                    color: Colors.black.withValues(alpha: 0.35),
                                  ),
                                ),
                              ),
                            if (isHit)
                              ColoredBox(
                                color: Colors.white.withValues(
                                  alpha: (hitFlashProgress * 0.72).clamp(0.0, 0.72),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
