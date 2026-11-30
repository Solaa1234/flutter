import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/art_assets.dart';
import '../models/card_model.dart';

/// 카드 세부정보 모달에 표시할 파싱된 카드 메타데이터
class CardDetailInfo {
  final String epithet;
  final int starCount;
  final int maxLevel;
  final String rarityBanner;
  final String jobTypeChar;
  final String skillName;
  final String normalSkillDesc;
  final String awakenedSkillDesc;
  final int hp;
  final int phys;
  final int mag;
  final int heal;
  final String illust;
  final String cv;
  final String obtain;
  final String profileText;
  final String lore;

  const CardDetailInfo({
    required this.epithet,
    required this.starCount,
    required this.maxLevel,
    required this.rarityBanner,
    required this.jobTypeChar,
    required this.skillName,
    required this.normalSkillDesc,
    required this.awakenedSkillDesc,
    required this.hp,
    required this.phys,
    required this.mag,
    required this.heal,
    required this.illust,
    required this.cv,
    required this.obtain,
    required this.profileText,
    required this.lore,
  });

  factory CardDetailInfo.fromCard(CardModel card) {
    final full = (card.fullTitle ?? '').trim();

    // 등급 기반 별 개수 / 최대 레벨 / 레어도 배너 결정
    int stars;
    int maxLv;
    String banner;
    switch (card.rarity) {
      case 'UR':
        stars = 6;
        maxLv = 60;
        banner = 'MILLION RARE';
      case 'SR':
        stars = 5;
        maxLv = 50;
        banner = 'SUPER RARE';
      case 'R':
        stars = 4;
        maxLv = 40;
        banner = 'RARE';
      default:
        stars = 2;
        maxLv = 20;
        banner = 'HIGH NORMAL';
    }

    // 카드 좌상단/우상단 타입 배지 (원작 '물' / '방' / '마' / '치')
    String typeChar;
    if (card.isCommon) {
      typeChar = '공';
    } else if (card.job == JobClass.mercenary) {
      typeChar = card.effect.contains('마법') ? '마' : '물';
    } else if (card.job == JobClass.wealthy) {
      typeChar = '방';
    } else if (card.job == JobClass.thief) {
      typeChar = '마';
    } else {
      typeChar = '치';
    }

    // 1. 이명 (마지막 [...☆N] 괄호에서 ☆ 이전 텍스트 추출)
    String epithet = '${card.job.label} 아서';
    final bracketMatches = RegExp(r'\[([^\]]+)\]').allMatches(full).toList();
    if (bracketMatches.isNotEmpty) {
      final rawTag = bracketMatches.last.group(1) ?? '';
      final starMatch = RegExp(r'☆\s*(\d+)').firstMatch(rawTag);
      if (starMatch != null) {
        final parsedStar = int.tryParse(starMatch.group(1) ?? '');
        if (parsedStar != null && parsedStar > stars && parsedStar <= 7) {
          stars = parsedStar;
        }
      }
      final cleaned = rawTag.replaceAll(RegExp(r'☆\s*\d+'), '').trim();
      if (cleaned.isNotEmpty) {
        epithet = cleaned;
      }
    }

    // 2. 일러스트 / 성우 / 획득처 추출
    String extractField(String label, List<String> stopLabels) {
      final stopPattern = stopLabels.map(RegExp.escape).join('|');
      final regex = RegExp(
        '${RegExp.escape(label)}\\s*:?\\s*(.+?)(?=\\s+(?:$stopPattern)|\$)',
      );
      final m = regex.firstMatch(full);
      final raw = m?.group(1)?.trim() ?? '';
      return raw.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
    }

    final illust = extractField('Illust:', [
      '성우:',
      '획득:',
      '능력치',
      '기본 능력치',
      'MAX 레벨',
      '프로필',
    ]);
    final cv = extractField('성우:', [
      '획득:',
      'Illust:',
      '능력치',
      '기본 능력치',
      'MAX 레벨',
      '프로필',
    ]);
    final obtain = extractField('획득:', [
      'Illust:',
      '성우:',
      '능력치',
      '기본 능력치',
      '프로필',
    ]);

    // 3. 보너스 패러미터 추출 (LvMAX 구간 우선 -> 마지막 매치 사용)
    int? lastIntMatch(String pattern) {
      final matches = RegExp(pattern).allMatches(full).toList();
      if (matches.isEmpty) return null;
      return int.tryParse(matches.last.group(1) ?? '');
    }

    final fallbackHp = (card.value * 0.22).round().clamp(150, 4200);
    final fallbackStat = (card.value * 0.035).round().clamp(30, 650);

    final hp = lastIntMatch(r'HP\s*:\s*(\d+)') ?? fallbackHp;
    final phys = lastIntMatch(r'물리\s*대미지\s*:\s*(\d+)') ??
        (card.job == JobClass.mercenary ? fallbackStat : 0);
    final mag = lastIntMatch(r'마법\s*대미지\s*:\s*(\d+)') ??
        (card.job == JobClass.thief ? fallbackStat : 0);
    final heal = lastIntMatch(r'회복량\s*:\s*(\d+)') ??
        (card.job == JobClass.bard ? fallbackStat : 0);

    // 4. 프로필 추출
    final profileMatch = RegExp(
      r'프로필\s+(.+?)(?=\s+스킬\s*\(각성\)|\s+카드\s*설명|$)',
    ).firstMatch(full);
    final profileText =
        profileMatch?.group(1)?.replaceAll(RegExp(r'\s{2,}'), ' · ').trim() ??
            '';

    // 5. 스킬 이름 & 각성 설명 & 카드 설명 추출
    String skillName = '${card.name} 스킬';
    String awakenedSkillDesc = _buildFallbackEffectDesc(card, isAwakened: true);

    final skillBlockMatch = RegExp(
      r'스킬\s*\(각성\)\s+(.+?)(?=\s+카드\s*설명|$)',
    ).firstMatch(full);
    if (skillBlockMatch != null) {
      final rawSkillBlock = skillBlockMatch.group(1)?.trim() ?? '';
      // 첫 다중 공백(2칸 이상)을 기준으로 스킬명과 효과 분리
      final parts = rawSkillBlock.split(RegExp(r'\s{2,}'));
      if (parts.length >= 2) {
        skillName = parts.first.trim();
        awakenedSkillDesc = parts
            .sublist(1)
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .join('\n');
      } else if (rawSkillBlock.isNotEmpty) {
        skillName = rawSkillBlock;
      }
    }

    final normalSkillDesc = _buildFallbackEffectDesc(card, isAwakened: false);

    String lore = '';
    final loreMatch = RegExp(r'카드\s*설명\s*(.*)$').firstMatch(full);
    if (loreMatch != null) {
      lore = loreMatch.group(1)?.trim() ?? '';
    }
    if (lore.isEmpty) {
      lore =
          '${card.attribute.label}속성의 힘을 지닌 ${card.job.label}(${card.job.role}) 아서의 기사 카드입니다. ${card.effect}';
    }

    return CardDetailInfo(
      epithet: epithet,
      starCount: stars,
      maxLevel: maxLv,
      rarityBanner: banner,
      jobTypeChar: typeChar,
      skillName: skillName,
      normalSkillDesc: normalSkillDesc,
      awakenedSkillDesc: awakenedSkillDesc,
      hp: hp,
      phys: phys,
      mag: mag,
      heal: heal,
      illust: illust.isNotEmpty ? illust : '-',
      cv: cv.isNotEmpty ? cv : '-',
      obtain: obtain.isNotEmpty ? obtain : '-',
      profileText: profileText,
      lore: lore,
    );
  }

  static String _buildFallbackEffectDesc(
    CardModel card, {
    required bool isAwakened,
  }) {
    final scaledVal = isAwakened ? card.value : (card.value * 0.6).round();
    final drawNote = isAwakened && card.drawBonus > 0
        ? '\n아군 / 드로우 +${card.drawBonus}'
        : '';

    if (card.isCommon) {
      return '${card.effect.isNotEmpty ? card.effect : "적 개체 / 적 공격력 약화 ($scaledVal)"}$drawNote';
    }
    switch (card.job) {
      case JobClass.mercenary:
        final dmgKind = card.effect.contains('마법') ? '마법검' : '물리';
        return '적 개체 / $dmgKind / $scaledVal의 ${card.attribute.label} 대미지$drawNote';
      case JobClass.wealthy:
        return '아군 전원 / 물리·마법 방어 $scaledVal 증가$drawNote';
      case JobClass.thief:
        final debuffVal = (scaledVal * 0.3).round();
        return '적 개체 / 마법 / $scaledVal의 ${card.attribute.label} 대미지\n적 공격력 -$debuffVal 약화$drawNote';
      case JobClass.bard:
        return '아군 전원 / $scaledVal 회복$drawNote';
    }
  }
}

/// 원작 괴리성 밀리언 아서 스타일의 카드 세부정보 모달 다이얼로그 표시
Future<void> showCardDetailDialog(
  BuildContext context, {
  required CardModel card,
  bool isLeader = false,
  bool initialProtected = false,
  ValueChanged<bool>? onProtectedChanged,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.86),
    builder: (ctx) => _CardDetailDialog(
      card: card,
      isLeader: isLeader,
      initialProtected: initialProtected,
      onProtectedChanged: onProtectedChanged,
    ),
  );
}

class _CardDetailDialog extends StatefulWidget {
  final CardModel card;
  final bool isLeader;
  final bool initialProtected;
  final ValueChanged<bool>? onProtectedChanged;

  const _CardDetailDialog({
    required this.card,
    required this.isLeader,
    required this.initialProtected,
    this.onProtectedChanged,
  });

  @override
  State<_CardDetailDialog> createState() => _CardDetailDialogState();
}

class _CardDetailDialogState extends State<_CardDetailDialog> {
  late final CardDetailInfo _info;
  late bool _isProtected;
  bool _showCharacterProfile = false;
  bool _voicePlaying = false;

  @override
  void initState() {
    super.initState();
    _info = CardDetailInfo.fromCard(widget.card);
    _isProtected = widget.initialProtected;
  }

  Color _attributeColor(CardAttribute attr) {
    switch (attr) {
      case CardAttribute.fire:
        return const Color(0xFFD63E30);
      case CardAttribute.wind:
        return const Color(0xFF2FA353);
      case CardAttribute.water:
        return const Color(0xFF2E7FD9);
    }
  }

  IconData _attributeIcon(CardAttribute attr) {
    switch (attr) {
      case CardAttribute.fire:
        return Icons.local_fire_department;
      case CardAttribute.wind:
        return Icons.eco;
      case CardAttribute.water:
        return Icons.water_drop;
    }
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final attrColor = _attributeColor(card.attribute);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: FittedBox(
          child: SizedBox(
            width: 1120,
            height: 630,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF171410),
                      Color(0xFF282118),
                      Color(0xFF14110D),
                    ],
                  ),
                  border: Border.all(
                    color: const Color(0xFF9C8454),
                    width: 2.2,
                  ),
                ),
                child: Stack(
                  children: [
                    // 배경 은은한 마법진/문장 장식
                    Positioned.fill(
                      child: CustomPaint(painter: _MagicCrestBackdropPainter()),
                    ),
                    // 본문 3열 레이아웃
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // [LEFT] 대형 카드 일러스트 + 프레임 + MILLION RARE 배너
                          SizedBox(
                            width: 382,
                            child: _buildLeftCardShowcase(card, attrColor),
                          ),
                          const SizedBox(width: 18),
                          // [CENTER] 카드 상단 프로필 + 스킬 / 보너스 패러미터
                          Expanded(
                            child: _buildCenterDetailPanel(card, attrColor),
                          ),
                          const SizedBox(width: 16),
                          // [RIGHT] 보호해제 / 캐릭터 세부 / 돌아가기 버튼
                          SizedBox(
                            width: 136,
                            child: _buildRightControlColumn(context),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLeftCardShowcase(CardModel card, Color attrColor) {
    return Column(
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFF6E08D),
                  Color(0xFFB38632),
                  Color(0xFFF2D679),
                  Color(0xFF7D5A1C),
                ],
              ),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.black87, width: 1.5),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black87,
                  blurRadius: 14,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // 카드 아트
                  ArtAssets.buildCardArtImage(card),
                  // 하단 명패 가독성을 위한 은은한 비네트
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0.0, 0.14, 0.72, 1.0],
                          colors: [
                            Colors.black.withValues(alpha: 0.42),
                            Colors.transparent,
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.78),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // 상단 바: 좌측 속성 엠블럼 / 중앙 별(★) / 우측 타입+보호 배지
                  Positioned(
                    top: 6,
                    left: 6,
                    right: 6,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 좌측 원형 속성 엠블럼
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                attrColor.withValues(alpha: 0.95),
                                Color.lerp(attrColor, Colors.black, 0.45)!,
                              ],
                            ),
                            border: Border.all(
                              color: const Color(0xFFF5E6B3),
                              width: 2.5,
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black54,
                                blurRadius: 5,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Icon(
                            _attributeIcon(card.attribute),
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 6),
                        // 별 등급 (★★★★★★)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Wrap(
                              spacing: -2,
                              children: List.generate(
                                _info.starCount,
                                (_) => const Icon(
                                  Icons.star,
                                  color: Color(0xFFFFD84D),
                                  size: 24,
                                  shadows: [
                                    Shadow(
                                      blurRadius: 3,
                                      offset: Offset(1, 1),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        // 우측 타입('물'/'마'/'방'/'치') + 보호 자물쇠 아이콘
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0xFFD8E4F0),
                                    Color(0xFF7D90A4),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(
                                  color: const Color(0xFF283444),
                                  width: 1.5,
                                ),
                              ),
                              child: Text(
                                _info.jobTypeChar,
                                style: const TextStyle(
                                  color: Color(0xFF182230),
                                  fontWeight: FontWeight.w900,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                            if (_isProtected) ...[
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.72),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: const Color(0xFFE7B657),
                                    width: 1.2,
                                  ),
                                ),
                                child: const Column(
                                  children: [
                                    Icon(
                                      Icons.lock,
                                      color: Color(0xFFFFD569),
                                      size: 16,
                                    ),
                                    Text(
                                      '보호',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  // 좌측 상단 LEADER 배지 (Leader 슬롯일 때)
                  if (widget.isLeader)
                    Positioned(
                      top: 60,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.amber,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Colors.black87, width: 1.2),
                        ),
                        child: const Text(
                          'LEADER ×1.5',
                          style: TextStyle(
                            color: Colors.black,
                            fontWeight: FontWeight.w900,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ),
                  // 하단 무지개빛 명패 (이명 + 카드명)
                  Positioned(
                    left: 8,
                    right: 8,
                    bottom: 8,
                    child: Column(
                      children: [
                        Container(
                          width: 240,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [
                                Color(0xFF7BE3FF),
                                Color(0xFFEAE2FF),
                                Color(0xFFFFD584),
                                Color(0xFFFF9CC9),
                              ],
                            ),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(6),
                            ),
                            border: Border.all(
                              color: const Color(0xFF3E3524),
                              width: 1.2,
                            ),
                          ),
                          child: Text(
                            _info.epithet,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF1F1D24),
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Color(0xFF4A433B),
                                Color(0xFF1F1B17),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: const Color(0xFFD9BE78),
                              width: 1.4,
                            ),
                          ),
                          child: Text(
                            card.name,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFFFFF4D1),
                              fontWeight: FontWeight.w900,
                              fontSize: 19,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        // 카드 하단 홀로그램 레어도 텍스트 (MILLION RARE / SUPER RARE 등)
        SizedBox(
          height: 36,
          child: Center(
            child: ShaderMask(
              shaderCallback: (bounds) => const LinearGradient(
                colors: [
                  Color(0xFF63D8FF),
                  Color(0xFF91FFB7),
                  Color(0xFFFFE57F),
                  Color(0xFFFF8AC4),
                  Color(0xFFB39DFF),
                ],
              ).createShader(bounds),
              child: Text(
                _info.rarityBanner,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  letterSpacing: 1.5,
                  shadows: [
                    Shadow(
                      blurRadius: 4,
                      offset: Offset(1.5, 1.5),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCenterDetailPanel(CardModel card, Color attrColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. 상단 포트레이트 + 레벨 / XP 바 / 명성 / COST
        _buildTopHeaderBox(card),
        const SizedBox(height: 10),
        // 2. 중단 + 스킬 또는 캐릭터 세부 정보
        Expanded(
          child: _showCharacterProfile
              ? _buildProfileLorePanel(card, attrColor)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 6, child: _buildSkillPanel(card, attrColor)),
                    const SizedBox(height: 10),
                    Expanded(flex: 3, child: _buildBonusParamsPanel()),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildTopHeaderBox(CardModel card) {
    return SizedBox(
      height: 112,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 좌측 카드 얼굴 크롭 + ▶ 보이스 버튼
          SizedBox(
            width: 196,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: const Color(0xFF7B6745),
                        width: 1.5,
                      ),
                    ),
                    child: FittedBox(
                      fit: BoxFit.cover,
                      alignment: const Alignment(0, -0.55),
                      child: SizedBox(
                        width: 196,
                        height: 240,
                        child: ArtAssets.buildCardArtImage(card),
                      ),
                    ),
                  ),
                ),
                // 하단 우측 그라데이션 페이드
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      gradient: LinearGradient(
                        stops: const [0.55, 1.0],
                        colors: [
                          Colors.transparent,
                          const Color(0xFF211C15).withValues(alpha: 0.92),
                        ],
                      ),
                    ),
                  ),
                ),
                // ▶ 보이스 버튼
                Positioned(
                  left: 6,
                  bottom: 6,
                  child: GestureDetector(
                    onTap: () {
                      setState(() => _voicePlaying = !_voicePlaying);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF2C658B), Color(0xFF153852)],
                        ),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: const Color(0xFF81C7EC),
                          width: 1.2,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _voicePlaying ? Icons.graphic_eq : Icons.play_arrow,
                            color: Colors.white,
                            size: 15,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _voicePlaying ? '재생 중' : '보이스',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // 우측 LV / 최대 레벨 / XP 바 / 명성 / COST
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(bottom: 4),
                      child: Text(
                        'LV.',
                        style: TextStyle(
                          color: Color(0xFFE7C677),
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${_info.maxLevel}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 34,
                        height: 1.0,
                      ),
                    ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '최대 레벨 : ${_info.maxLevel}',
                        style: const TextStyle(
                          color: Color(0xFFD7CCB8),
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                // 경험치 바
                Container(
                  height: 12,
                  padding: const EdgeInsets.all(1.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF101318),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: const Color(0xFF7B858F),
                      width: 1.2,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: 1.0,
                      child: Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Color(0xFF1B8FB5),
                              Color(0xFF4BE2FF),
                              Color(0xFF2AAED6),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // 명성 / COST / CP 배지
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    children: [
                      const Icon(
                        Icons.workspace_premium,
                        color: Color(0xFFFFCE59),
                        size: 18,
                      ),
                      const SizedBox(width: 4),
                      const Text(
                        '명성: 1',
                        style: TextStyle(
                          color: Color(0xFFFFE199),
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Text(
                        'COST: ${card.cost}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black45,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Colors.amberAccent),
                        ),
                        child: Text(
                          'CP ${card.deckCost}',
                          style: const TextStyle(
                            color: Colors.amberAccent,
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_voicePlaying && _info.cv != '-')
                  Text(
                    'CV: ${_info.cv} — "명령을 내려주시죠, 아서님!"',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF8BE2FF),
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionFrame({
    required Widget header,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1A1712).withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: const Color(0xFF9F844F),
          width: 1.8,
        ),
        boxShadow: const [
          BoxShadow(
            color: Colors.black54,
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF6B5836), Color(0xFF3E311D)],
              ),
              borderRadius: BorderRadius.vertical(top: Radius.circular(6)),
            ),
            child: header,
          ),
          Expanded(child: child),
        ],
      ),
    );
  }

  Widget _buildSkillPanel(CardModel card, Color attrColor) {
    return _buildSectionFrame(
      header: Row(
        children: [
          Container(
            width: 18,
            height: 18,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFFEBC974),
            ),
            child: const Icon(Icons.add, color: Color(0xFF2B2010), size: 14),
          ),
          const SizedBox(width: 6),
          const Text(
            '스킬',
            style: TextStyle(
              color: Color(0xFFFFF0C8),
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
            decoration: BoxDecoration(
              color: attrColor.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white54, width: 0.8),
            ),
            child: Text(
              '${card.job.label} · ${card.attribute.label}속성',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              _info.skillName,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 22,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${_info.epithet} · ${card.rarity}${card.isCommon ? " (전 직업 공용)" : ""}',
              style: const TextStyle(
                color: Color(0xFFD2C7B0),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Divider(color: Color(0xFF4F4330), height: 18),
            // 통상 효과
            Row(
              children: [
                _buildSkillModeTag('통상', isAwakened: false),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _info.normalSkillDesc,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFE7DFD0),
                      fontSize: 14,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // 각성 효과
            Row(
              children: [
                _buildSkillModeTag('각성', isAwakened: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _info.awakenedSkillDesc,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSkillModeTag(String label, {required bool isAwakened}) {
    return Container(
      width: 58,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isAwakened
              ? const [Color(0xFFB48C3C), Color(0xFF543F17)]
              : const [Color(0xFF5A4E40), Color(0xFF2B241D)],
        ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isAwakened
              ? const Color(0xFFFFDE7D)
              : const Color(0xFF8C7A63),
          width: isAwakened ? 1.8 : 1.2,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: isAwakened ? const Color(0xFFFFF4C7) : const Color(0xFFD6CCBE),
          fontWeight: FontWeight.w900,
          fontSize: 14,
        ),
      ),
    );
  }

  Widget _buildBonusParamsPanel() {
    return _buildSectionFrame(
      header: const Row(
        children: [
          Icon(Icons.person_pin, color: Color(0xFFEBC974), size: 17),
          SizedBox(width: 6),
          Text(
            '보너스 패러미터',
            style: TextStyle(
              color: Color(0xFFFFF0C8),
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            Row(
              children: [
                Expanded(child: _buildParamPair('HP', _info.hp)),
                const SizedBox(width: 24),
                Expanded(child: _buildParamPair('물리 대미지', _info.phys)),
              ],
            ),
            Row(
              children: [
                Expanded(child: _buildParamPair('마법 대미지', _info.mag)),
                const SizedBox(width: 24),
                Expanded(child: _buildParamPair('회복량', _info.heal)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildParamPair(String label, int value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFFEADFC9),
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          '$value',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }

  Widget _buildProfileLorePanel(CardModel card, Color attrColor) {
    return _buildSectionFrame(
      header: Row(
        children: [
          const Icon(Icons.menu_book, color: Color(0xFFEBC974), size: 17),
          const SizedBox(width: 6),
          const Text(
            '캐릭터 세부 정보',
            style: TextStyle(
              color: Color(0xFFFFF0C8),
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
          const Spacer(),
          Text(
            '전투 수치: ${card.value}',
            style: const TextStyle(
              color: Color(0xFFFFD873),
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildMetaRow('직업 / 속성', '${card.job.label} (${card.job.role}) / ${card.attribute.label}속성'),
            _buildMetaRow('Illust', _info.illust),
            _buildMetaRow('성우 (CV)', _info.cv),
            _buildMetaRow('획득 경로', _info.obtain),
            if (_info.profileText.isNotEmpty)
              _buildMetaRow('프로필', _info.profileText),
            const Divider(color: Color(0xFF4F4330), height: 22),
            const Text(
              '카드 설명',
              style: TextStyle(
                color: Color(0xFFFFDC87),
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _info.lore,
              style: const TextStyle(
                color: Color(0xFFF0EAE0),
                fontSize: 14,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetaRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: const TextStyle(
                color: Color(0xFFD6C39A),
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRightControlColumn(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        const Spacer(),
        // 보호해제 / 보호설정 오렌지 원형 버튼
        _buildCircleActionButton(
          icon: _isProtected ? Icons.lock_open : Icons.lock,
          label: _isProtected ? '보호해제' : '보호설정',
          topColor: const Color(0xFFFFAE2B),
          bottomColor: const Color(0xFFC25E07),
          borderColor: const Color(0xFFFFE598),
          onTap: () {
            setState(() => _isProtected = !_isProtected);
            widget.onProtectedChanged?.call(_isProtected);
          },
        ),
        const SizedBox(height: 22),
        // 캐릭터 세부 / 스킬 정보 블루-실버 원형 버튼
        _buildCircleActionButton(
          icon: _showCharacterProfile ? Icons.auto_awesome : Icons.badge,
          label: _showCharacterProfile ? '스킬\n정보' : '캐릭터\n세부',
          topColor: const Color(0xFF425971),
          bottomColor: const Color(0xFF1D2835),
          borderColor: const Color(0xFFC5D5E6),
          onTap: () {
            setState(() => _showCharacterProfile = !_showCharacterProfile);
          },
        ),
        const Spacer(),
        // 돌아가기 우하단 버튼
        Align(
          alignment: Alignment.bottomRight,
          child: GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              width: 132,
              height: 46,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF396993), Color(0xFF162C42)],
                ),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFF8BBCE2),
                  width: 1.8,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black87,
                    blurRadius: 6,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.undo, color: Colors.white, size: 18),
                  SizedBox(width: 6),
                  Text(
                    '돌아가기',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCircleActionButton({
    required IconData icon,
    required String label,
    required Color topColor,
    required Color bottomColor,
    required Color borderColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 108,
        height: 108,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFEDE2BF), Color(0xFF7B673D)],
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black87,
              blurRadius: 8,
              offset: Offset(0, 4),
            ),
          ],
        ),
        padding: const EdgeInsets.all(4),
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [topColor, bottomColor],
            ),
            border: Border.all(color: borderColor, width: 1.6),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white, size: 30),
              const SizedBox(height: 3),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 13,
                  height: 1.1,
                  shadows: [
                    Shadow(blurRadius: 3),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 원작 카드 상세 화면 뒤편의 은은한 금빛 원형 문장 페인터
class _MagicCrestBackdropPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.62, size.height * 0.52);
    final outerPaint = Paint()
      ..color = const Color(0xFFD7B669).withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    final fillGlow = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFD6B464).withValues(alpha: 0.12),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: 260));

    canvas.drawCircle(center, 260, fillGlow);
    canvas.drawCircle(center, 230, outerPaint);
    canvas.drawCircle(center, 198, outerPaint..strokeWidth = 1.2);
    canvas.drawCircle(center, 118, outerPaint..strokeWidth = 1.5);

    for (var i = 0; i < 12; i++) {
      final angle = (math.pi * 2 / 12) * i;
      final p1 = Offset(
        center.dx + math.cos(angle) * 198,
        center.dy + math.sin(angle) * 198,
      );
      final p2 = Offset(
        center.dx + math.cos(angle) * 230,
        center.dy + math.sin(angle) * 230,
      );
      canvas.drawLine(p1, p2, outerPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
