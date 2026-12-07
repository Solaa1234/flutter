import 'package:flutter/material.dart';

import '../models/boss_model.dart';

/// 보스(동화형 올트리트 / 키메라 드래곤) 16:9 비주얼 스테이지 (비율 유지 + 피격 플래시/넉백 + 부위 파괴 연출)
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
          Color(0xFF2B0F14), // 화산 잿빛 하늘 상단
          Color(0xFF4A181B), // 붉은 화염 구름
          Color(0xFF7B281E), // 용암 지평선
          Color(0xFF3E1C1A), // 암석 지대
          Color(0xFF2B1819), // 화산암 중단
          Color(0xFF1A1012), // 어두운 바닥
        ];
      case BossId.windDragon:
        bgColors = const [
          Color(0xFF3E63BE), // 상단 푸른 하늘
          Color(0xFF8EC0E8), // 중상단 밝은 하늘
          Color(0xFFE4EEF5), // 지평선 흰 구름층
          Color(0xFF98A959), // 원경 황록 평원
          Color(0xFF5D7B3B), // 중경 초원
          Color(0xFF3F5626), // 하단 잔디
        ];
      case BossId.oltrite:
        bgColors = const [
          Color(0xFF4762BB), // 상단 푸른 하늘
          Color(0xFF9AC8E8), // 중상단 밝은 하늘
          Color(0xFFDFEDF2), // 지평선 구름층
          Color(0xFF8AA45B), // 초원 상단
          Color(0xFF728E44), // 초원 중단
          Color(0xFF4D662A), // 하단 잔디
        ];
      case BossId.chunhyang:
        bgColors = const [
          Color(0xFF4B63A6), // 얼음 신전 상단 청보라
          Color(0xFF7B98D4), // 상단 빙결 기둥빛
          Color(0xFFB5D8F6), // 중앙 빙광·꽃빛 하이라이트
          Color(0xFF8CC4EC), // 빙결 스테이지 중단
          Color(0xFF5D8EC4), // 하단 푸른 빙판
          Color(0xFF39588A), // 최하단 그림자
        ];
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. 16:9 테마 배경 (올트리트: 초원/하늘, 키메라 드래곤: 화산/용암, 윈드 드래곤: 천공/폭풍)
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

        // 2. 보스 원본 비율(590:390) 유지 배치 + 좌우/상하 소프트 페더링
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
                            // 하프(우측) 파괴 시 우측 영역 어둡게 처리 (단일보스 제외)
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
                            // 콩나무(상단/배경) 파괴 시 상단 영역 톤 다운 (단일보스 제외)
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
                            // 피격 시 선명한 백색 히트 플래시 효과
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
