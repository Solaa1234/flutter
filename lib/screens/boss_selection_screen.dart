import 'dart:async';

import 'package:flutter/material.dart';

import '../models/boss_model.dart';
import '../models/card_model.dart';
import '../services/game_save_service.dart';
import '../services/sound_service.dart';
import '../widgets/cathedral_hall_backdrop.dart';
import '../widgets/game_menu_button.dart';
import '../widgets/oltrite_boss_stage.dart';
import 'raid_deck_screen.dart';

class BossSelectionScreen extends StatefulWidget {
  final Map<JobClass, List<CardModel>>? initialDecks;
  final JobClass initialJob;

  const BossSelectionScreen({
    super.key,
    this.initialDecks,
    this.initialJob = JobClass.mercenary,
  });

  @override
  State<BossSelectionScreen> createState() => _BossSelectionScreenState();
}

class _BossSelectionScreenState extends State<BossSelectionScreen> {
  BossId _selectedBossId = BossId.oltrite;
  Map<JobClass, List<CardModel>>? _currentDecks;

  @override
  void initState() {
    super.initState();
    _currentDecks = widget.initialDecks;
  }

  Future<void> _goToDeckScreen(BuildContext context) async {
    unawaited(SoundService().playSfx(SfxType.click));
    final updatedDecks = await Navigator.push<Map<JobClass, List<CardModel>>>(
      context,
      MaterialPageRoute(
        builder: (_) => RaidDeckScreen(
          initialDecks: _currentDecks,
          initialJob: widget.initialJob,
          bossId: _selectedBossId,
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      if (updatedDecks != null) {
        _currentDecks = updatedDecks;
      }
    });
  }

  void _onBossCardTap(BossId bossId) {
    SoundService().playSfx(SfxType.click);
    if (_selectedBossId == bossId) {
      _goToDeckScreen(context);
    } else {
      setState(() {
        _selectedBossId = bossId;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedBoss = BossModel.createById(_selectedBossId);
    final clearRecord = GameSaveService().getBossRecord(_selectedBossId.name);

    final String coreHint;
    final String weaponDesc;
    switch (_selectedBossId) {
      case BossId.chimeraDragon:
        coreHint = '공략 핵심: 빛속성으로 좌우 암속성 파츠 선파괴, 어둠속성으로 빛 본체 집중 공략!';
        weaponDesc = '파괴 시 브레스 봉인 & 공격력 50% 감소';
      case BossId.windDragon:
        coreHint = '공략 핵심: 부위 없는 풍속성 단일 보스! 화속성 화력으로 집중 공략!';
        weaponDesc = '';
      case BossId.oltrite:
        coreHint = '공략 핵심: 화속성으로 콩나무 [무기] 최우선 파괴!';
        weaponDesc = '파괴 시 전체공격 봉인 & 공격력 50% 감소';
      case BossId.chunhyang:
        coreHint =
            'TIP: 한빙의 가락은 방패 너머로 스며듭니다. 거센 공세로 춘향을 동요시키면 뜻밖의 역전 기회가 열립니다.';
        weaponDesc = '파괴 시 대폭격 봉인 & 공격력 50% 감소';
    }

    return Scaffold(
      backgroundColor: const Color(0xFF171512),
      body: SafeArea(
        child: Stack(
          children: [
            const Positioned.fill(child: CathedralHallBackdrop()),

            // ── [1] 상단 원작 스타일 HUD 바 ──
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: Column(
                children: [
                  _buildTopHud(context),
                  Container(
                    width: double.infinity,
                    height: 24,
                    color: Colors.black.withValues(alpha: 0.65),
                    padding: const EdgeInsets.only(left: 250, right: 16),
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '보스와 난이도를 선택해 주세요 (선택된 보스를 다시 누르면 덱 편성으로 이동)',
                      style: TextStyle(
                        color: Colors.amber.shade200,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── [2] 메인 좌/중/우 원작 구도 영역 ──
            Positioned(
              left: 16,
              right: 16,
              top: 84,
              bottom: 14,
              child: Row(
                children: [
                  // 좌측: 선택된 보스 비주얼 + 3부위 정보 + 최고 기록
                  Expanded(
                    flex: 5,
                    child: Column(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: Colors.amber.withValues(alpha: 0.5),
                                  width: 1.5,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  OltriteBossStage(boss: selectedBoss, compact: true),
                                  Positioned(
                                    top: 10,
                                    left: 10,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.75),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: Colors.amber),
                                      ),
                                      child: Text(
                                        selectedBoss.name,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (clearRecord != null)
                                    Positioned(
                                      top: 10,
                                      right: 10,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.amber.shade900.withValues(alpha: 0.9),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: Colors.amberAccent),
                                        ),
                                        child: Text(
                                          'BEST: ${clearRecord.bestRank} (${clearRecord.bestTurns}턴)',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ),
                                  Positioned(
                                    bottom: 8,
                                    left: 10,
                                    right: 10,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.78),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        coreHint,
                                        style: const TextStyle(
                                          color: Colors.greenAccent,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        // 부위 정보 카드 (단일 보스면 본체 + 단일 보스 기믹 안내만 표시)
                        if (selectedBoss.isSinglePart) ...[
                          _partInfoTile(
                            selectedBoss.body,
                            '양옆 파츠 없는 단일 보스 · HP 0 달성 시 토벌 승리',
                            Colors.redAccent,
                          ),
                          const SizedBox(height: 5),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: Colors.greenAccent.withValues(alpha: 0.5),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '보스 기믹: 단일 보스전 (기본 공격 ${selectedBoss.baseAttack})',
                                  style: const TextStyle(
                                    color: Colors.greenAccent,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  '짝수 턴마다 질풍 공명(+10%) · 3턴(5코) 마법 전체 브레스 주의',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else ...[
                          _partInfoTile(
                            selectedBoss.weapon,
                            weaponDesc,
                            Colors.greenAccent,
                          ),
                          const SizedBox(height: 5),
                          _partInfoTile(
                            selectedBoss.body,
                            'HP 0 달성 시 토벌 승리 (기본 공격 ${selectedBoss.baseAttack})',
                            Colors.redAccent,
                          ),
                          const SizedBox(height: 5),
                          _partInfoTile(
                            selectedBoss.shield,
                            '파괴 시 배리어 피해 경감 ${(selectedBoss.shieldReductionRate * 100).round()}% 해제',
                            Colors.orangeAccent,
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(width: 16),

                  // 중앙: 원작 스타일 난이도 선택 카드 목록
                  Expanded(
                    flex: 5,
                    child: Center(
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _buildDifficultyCard(
                              context,
                              title: '지옥급 · 가희형 춘향',
                              staminaCost: 50,
                              badgeText: 'HELL',
                              isUnlocked: true,
                              isHighlighted:
                                  _selectedBossId == BossId.chunhyang,
                              actionLabel: _selectedBossId == BossId.chunhyang
                                  ? '덱 편성 후 출격'
                                  : '보스 선택',
                              onTap: () => _onBossCardTap(BossId.chunhyang),
                            ),
                            const SizedBox(height: 10),
                            _buildDifficultyCard(
                              context,
                              title: '초특급 · 키메라 드래곤',
                              staminaCost: 45,
                              badgeText: 'NEW',
                              isUnlocked: true,
                              isHighlighted:
                                  _selectedBossId == BossId.chimeraDragon,
                              actionLabel:
                                  _selectedBossId == BossId.chimeraDragon
                                      ? '덱 편성 후 출격'
                                      : '보스 선택',
                              onTap: () =>
                                  _onBossCardTap(BossId.chimeraDragon),
                            ),
                            const SizedBox(height: 10),
                            _buildDifficultyCard(
                              context,
                              title: '특급 · 동화형 올트리트',
                              staminaCost: 35,
                              badgeText: 'MVP',
                              isUnlocked: true,
                              isHighlighted: _selectedBossId == BossId.oltrite,
                              actionLabel: _selectedBossId == BossId.oltrite
                                  ? '덱 편성 후 출격'
                                  : '보스 선택',
                              onTap: () => _onBossCardTap(BossId.oltrite),
                            ),
                            const SizedBox(height: 10),
                            _buildDifficultyCard(
                              context,
                              title: '초특급 · 1등급 윈드 드래곤',
                              staminaCost: 45,
                              badgeText: 'WIND',
                              isUnlocked: true,
                              isHighlighted:
                                  _selectedBossId == BossId.windDragon,
                              actionLabel: _selectedBossId == BossId.windDragon
                                  ? '덱 편성 후 출격'
                                  : '보스 선택',
                              onTap: () => _onBossCardTap(BossId.windDragon),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(width: 14),

                  // 우측: 원작 원형 탭 아이콘 (노멀 / 열쇠퀘스트 / 개최예정) + 돌아가기
                  SizedBox(
                    width: 118,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          children: [
                            _buildRightCircleMenu(
                              Icons.map,
                              '노멀',
                              Colors.green.shade700,
                              isActive: true,
                            ),
                            const SizedBox(height: 14),
                            _buildRightCircleMenu(
                              Icons.vpn_key,
                              '열쇠퀘스트',
                              Colors.amber.shade700,
                              onTap: () => _showPrepSnack(context, '열쇠퀘스트는 준비 중입니다.'),
                            ),
                            const SizedBox(height: 14),
                            _buildRightCircleMenu(
                              Icons.alarm,
                              '개최예정',
                              Colors.indigo.shade700,
                              onTap: () => _showPrepSnack(context, '개최예정 일정은 준비 중입니다.'),
                            ),
                          ],
                        ),
                        // 우측 하단 청색 돌아가기 버튼
                        SizedBox(
                          width: double.infinity,
                          height: 44,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1E3A8A),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                                side: BorderSide(
                                  color: Colors.lightBlueAccent.shade100,
                                  width: 1.5,
                                ),
                              ),
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.undo, size: 16),
                            label: const Text(
                              '돌아가기',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopHud(BuildContext context) {
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2D313D), Color(0xFF171A22)],
        ),
        border: Border(
          bottom: BorderSide(color: Colors.amber.shade600, width: 1.5),
        ),
      ),
      child: Row(
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '난이도 선택',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  height: 1.0,
                  shadows: [Shadow(blurRadius: 4)],
                ),
              ),
              Text(
                '에네미 셀렉트',
                style: TextStyle(
                  color: Colors.amber.shade300,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(width: 24),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.white24),
            ),
            child: const Text(
              'LV. 149',
              style: TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.orange.withValues(alpha: 0.5)),
            ),
            child: Text(
              '퀘스트 94 / 94',
              style: TextStyle(
                color: Colors.orange.shade200,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const Spacer(),
          const GameMenuButton(
            screenGuide: '보스 선택: 특급 · 동화형 올트리트를 선택해 덱 편성 및 레이드에 입장할 수 있습니다.',
          ),
        ],
      ),
    );
  }

  Widget _buildDifficultyCard(
    BuildContext context, {
    required String title,
    required int staminaCost,
    required String badgeText,
    required bool isUnlocked,
    bool isHighlighted = false,
    String? actionLabel,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: isUnlocked
          ? onTap
          : () => _showPrepSnack(context, '$title 난이도는 MVP 미지원입니다. 특급을 선택해 주세요.'),
      child: Container(
        height: 112,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isHighlighted
                ? [
                    const Color(0xFFFFE082),
                    const Color(0xFFFFCA28),
                    const Color(0xFFF57F17),
                  ]
                : (isUnlocked
                    ? [const Color(0xFFE0E0E0), const Color(0xFF9E9E9E)]
                    : [const Color(0xFF4A4A52), const Color(0xFF2B2B32)]),
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isHighlighted ? Colors.white : Colors.grey.shade500,
            width: isHighlighted ? 2.5 : 1.5,
          ),
          boxShadow: isHighlighted
              ? [
                  BoxShadow(
                    color: Colors.amber.withValues(alpha: 0.45),
                    blurRadius: 14,
                    spreadRadius: 1,
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            // 좌측 원형 보물상자 엠블럼
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isUnlocked ? Colors.amber.shade900 : Colors.grey.shade800,
                border: Border.all(color: Colors.white, width: 2.5),
              ),
              child: Icon(
                isUnlocked ? Icons.card_giftcard : Icons.lock_outline,
                color: isUnlocked ? Colors.amberAccent : Colors.white54,
                size: 34,
              ),
            ),
            const SizedBox(width: 12),

            // 우측 난이도 타이틀 & 소비 스태미나 / 출격 버튼
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // 상단 어두운 타이틀 바
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1F1E24),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: isUnlocked ? Colors.white : Colors.white54,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: isHighlighted
                                ? Colors.redAccent.shade700
                                : Colors.black54,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            badgeText,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 하단 소비 스태미나 & 출격 버튼
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '소비 퀘스트  $staminaCost',
                        style: TextStyle(
                          color: isHighlighted
                              ? const Color(0xFF2B1B00)
                              : Colors.white60,
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      if (actionLabel != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.redAccent.shade700,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.white),
                          ),
                          child: Text(
                            actionLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRightCircleMenu(
    IconData icon,
    String label,
    Color color, {
    bool isActive = false,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [color.withValues(alpha: 0.9), Colors.black87],
              ),
              border: Border.all(
                color: isActive ? Colors.amberAccent : Colors.grey.shade400,
                width: isActive ? 3 : 2,
              ),
            ),
            child: Icon(icon, color: Colors.white, size: 30),
          ),
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
            decoration: BoxDecoration(
              color: Colors.black87,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: isActive ? Colors.amberAccent : Colors.white70,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _partInfoTile(BossPartModel part, String effect, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${part.name} (${part.attribute.label})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  effect,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white60, fontSize: 9.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'HP ${part.maxHp}',
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  void _showPrepSnack(BuildContext context, String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }
}
