import 'package:flutter/material.dart';

import '../models/art_assets.dart';
import '../models/card_model.dart';
import '../services/game_save_service.dart';
import '../services/sound_service.dart';
import '../widgets/central_hall_backdrop.dart';
import '../widgets/game_menu_button.dart';
import '../widgets/tutorial_dialog.dart';
import 'boss_selection_screen.dart';
import 'raid_deck_screen.dart';

class LobbyScreen extends StatefulWidget {
  const LobbyScreen({super.key});

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _glowController;
  late Animation<double> _glowAnim;

  // 로비에서 관리하는 기본 덱 상태 (직업별 10장)
  final Map<JobClass, List<CardModel>> _cardPools = {};
  final Map<JobClass, List<CardModel>> _equippedDecks = {};

  // 로비 중앙에 표시 중인 아서 직업
  JobClass _selectedLobbyJob = JobClass.mercenary;

  @override
  void initState() {
    super.initState();

    // 카드 풀 초기화 (로컬 저장된 덱 우선 복원, 없으면 추천 덱)
    final saveService = GameSaveService();
    for (final job in JobClass.values) {
      final pool = CardModel.getCardPoolByJob(job);
      _cardPools[job] = pool;
      _equippedDecks[job] =
          saveService.getSavedDeck(job) ?? CardModel.buildRecommendedDeck(pool);
    }

    // 퀘스트 버튼 글로우 애니메이션
    _glowController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..repeat(reverse: true);
    _glowAnim = Tween<double>(begin: 0.45, end: 1.0).animate(
      CurvedAnimation(parent: _glowController, curve: Curves.easeInOut),
    );

    // 최초 실행 시 초보자 튜토리얼 1회 자동 표시
    if (saveService.isLoaded && !saveService.tutorialSeen) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await showTcgTutorialDialog(context);
        await GameSaveService().markTutorialSeen();
      });
    }
  }

  @override
  void dispose() {
    _glowController.dispose();
    super.dispose();
  }

  String _dialogueForJob(JobClass job) {
    switch (job) {
      case JobClass.mercenary:
        return '전투 준비는 완료됐다! 우측의 퀘스트 버튼을 눌러\n강적 [동화형 올트리트] 레이드에 출격하자!';
      case JobClass.wealthy:
        return '홀수 턴 물리, 짝수 턴 마법 공격이 날아옵니다.\n방어 카드와 드로우 지원은 제게 맡겨 주시죠.';
      case JobClass.thief:
        return '적의 공격력을 깎고 약점을 찌르는 게 핵심이야!\n먼저 콩나무부터 빠르게 끊어내자고!';
      case JobClass.bard:
        return '모두 다치지 않게 회복과 지원 준비 완료했어요!\n체인도 맞춰서 함께 힘내요!';
    }
  }

  void _cycleLobbyJob(int delta) {
    const jobs = JobClass.values;
    final currentIdx = jobs.indexOf(_selectedLobbyJob);
    final nextIdx = (currentIdx + delta + jobs.length) % jobs.length;
    setState(() {
      _selectedLobbyJob = jobs[nextIdx];
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1E2E),
      body: SafeArea(
        child: Stack(
          children: [
            // ── 1. 원작 중앙광장(센트럴 홀) 판타지 배경 ──
            const Positioned.fill(
              child: CentralHallBackdrop(),
            ),

            // ── 2. 상단 HUD + 안내 바 ──
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: Column(
                children: [
                  _buildTopHud(),
                  _buildSubHeaderBar(),
                ],
              ),
            ),

            // ── 3. 좌측 상단 공지사항 + 초보자 튜토리얼 + 게임 종료 원형 아이콘 ──
            Positioned(
              left: 16,
              top: 90,
              child: Column(
                children: [
                  _buildNoticeCircleButton(),
                  const SizedBox(height: 12),
                  _buildTutorialCircleButton(),
                  const SizedBox(height: 12),
                  _buildExitCircleButton(),
                ],
              ),
            ),

            // ── 4. 좌측 중앙 전신 아서 캐릭터 + 좌우 전환 버튼 ──
            Positioned(
              left: 56,
              top: 76,
              bottom: 64,
              width: 390,
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  GestureDetector(
                    onTap: () => _cycleLobbyJob(1),
                    child: SizedBox(
                      width: 320,
                      height: 540,
                      child: Image.asset(
                        ArtAssets.jobFullPortraitPath(_selectedLobbyJob),
                        fit: BoxFit.contain,
                        alignment: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: 190,
                    child: _jobSwitchArrow(Icons.chevron_left, () => _cycleLobbyJob(-1)),
                  ),
                  Positioned(
                    right: 0,
                    top: 190,
                    child: _jobSwitchArrow(Icons.chevron_right, () => _cycleLobbyJob(1)),
                  ),
                ],
              ),
            ),

            // ── 5. 좌측 하단 원작 스타일 흰색 말풍선 대사창 ──
            Positioned(
              left: 28,
              bottom: 102,
              width: 560,
              child: _buildSpeechBubble(),
            ),

            // ── 6. 우측 상단 이벤트/레이드 배너 ──
            Positioned(
              right: 22,
              top: 92,
              width: 420,
              child: _buildRaidEventBanner(),
            ),

            // ── 7. 우측 중앙 원작 대형 원형 적색·금테 [퀘스트] 버튼 ──
            Positioned(
              right: 175,
              top: 245,
              child: _buildCircularQuestButton(),
            ),

            // ── 8. 우측 보조 아이콘 (현재 덱 / 아레나) ──
            Positioned(
              right: 22,
              top: 235,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _buildDeckSummaryCard(),
                  const SizedBox(height: 12),
                  _buildArenaQuickBadge(),
                ],
              ),
            ),

            // ── 9. 하단 타원형 글로시 네비게이션 바 ──
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _buildBottomNav(),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────
  // 상단 HUD (중앙광장 타이틀 + 스탯 + MENU)
  // ─────────────────────────────────────────────
  Widget _buildTopHud() {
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
          // 중앙광장 타이틀 엠블럼
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '중앙광장',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  height: 1.0,
                  shadows: [
                    Shadow(blurRadius: 4, offset: Offset(1, 2)),
                  ],
                ),
              ),
              Text(
                '센트럴 홀',
                style: TextStyle(
                  color: Colors.amber.shade300,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(width: 24),

          // LV 배지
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

          // 스태미나 / 탐색 게이지 블록
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '스태미나',
                    style: TextStyle(
                      color: Colors.orange.shade300,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    width: 120,
                    height: 12,
                    decoration: BoxDecoration(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.white30),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(5),
                          child: const LinearProgressIndicator(
                            value: 1.0,
                            minHeight: 10,
                            backgroundColor: Colors.transparent,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              Color(0xFFE64A19),
                            ),
                          ),
                        ),
                        const Text(
                          '94 / 94',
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
              ),
              const SizedBox(height: 3),
              Row(
                children: [
                  Text(
                    '탐색',
                    style: TextStyle(
                      color: Colors.lightGreenAccent.shade400,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 16),
                  ...List.generate(
                    4,
                    (_) => Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Icon(
                        Icons.directions_walk,
                        size: 13,
                        color: Colors.lightGreenAccent.shade400,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(width: 18),

          // 크리스탈 & 골드
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.cyanAccent.withValues(alpha: 0.4)),
            ),
            child: const Row(
              children: [
                Icon(Icons.diamond, color: Colors.cyanAccent, size: 14),
                SizedBox(width: 4),
                Text(
                  '10',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(width: 12),
                Icon(Icons.monetization_on, color: Colors.amber, size: 14),
                SizedBox(width: 4),
                Text(
                  '2.2K',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),

          const Spacer(),

          // MENU 버튼
          const GameMenuButton(
            showReturnToLobby: false,
            screenGuide: '로비 캐릭터를 터치하거나 화살표로 4직업 아서를 전환할 수 있습니다.',
          ),
        ],
      ),
    );
  }

  Widget _buildSubHeaderBar() {
    return Container(
      width: double.infinity,
      height: 24,
      color: Colors.black.withValues(alpha: 0.65),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Text(
            '메뉴를 선택해 주세요',
            style: TextStyle(
              color: Colors.amber.shade300,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
          const Spacer(),
          Text(
            '캐릭터(${_selectedLobbyJob.label})를 터치하면 다른 아서로 전환됩니다',
            style: const TextStyle(color: Colors.white60, fontSize: 10),
          ),
        ],
      ),
    );
  }

  Widget _buildExitCircleButton() {
    return GestureDetector(
      key: const Key('lobby_exit_button'),
      onTap: () {
        SoundService().playSfx(SfxType.click);
        showExitGameConfirmDialog(context);
      },
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.red.shade900.withValues(alpha: 0.85),
              border: Border.all(color: Colors.redAccent, width: 2),
            ),
            child: const Center(
              child: Icon(
                Icons.power_settings_new,
                color: Colors.white,
                size: 22,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.78),
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Text(
              '게임 종료',
              style: TextStyle(
                color: Colors.redAccent,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTutorialCircleButton() {
    return GestureDetector(
      key: const Key('lobby_tutorial_button'),
      onTap: () {
        SoundService().playSfx(SfxType.click);
        showTcgTutorialDialog(context);
      },
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.indigo.shade900.withValues(alpha: 0.85),
              border: Border.all(color: Colors.cyanAccent, width: 2),
            ),
            child: const Center(
              child: Icon(
                Icons.school,
                color: Colors.cyanAccent,
                size: 22,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.78),
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Text(
              '튜토리얼',
              style: TextStyle(
                color: Colors.cyanAccent,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoticeCircleButton() {
    return GestureDetector(
      onTap: _showNoticeDialog,
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withValues(alpha: 0.72),
              border: Border.all(color: Colors.grey.shade400, width: 2),
            ),
            child: const Center(
              child: Icon(
                Icons.priority_high,
                color: Colors.amber,
                size: 24,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Text(
              '공지사항',
              style: TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _jobSwitchArrow(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 30,
        height: 46,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white24),
        ),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
    );
  }

  Widget _buildSpeechBubble() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.blueGrey.shade700, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _selectedLobbyJob.color,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              _selectedLobbyJob.label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _dialogueForJob(_selectedLobbyJob),
              style: const TextStyle(
                color: Color(0xFF1F2430),
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRaidEventBanner() {
    return GestureDetector(
      onTap: _onQuestPressed,
      child: Container(
        height: 82,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF880E4F), Color(0xFFD84315), Color(0xFFFF8F00)],
          ),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.amber.shade200, width: 2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(8),
              ),
              child: SizedBox(
                width: 116,
                height: double.infinity,
                child: Image.asset(
                  ArtAssets.bossOltrite,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      '괴리성 밀리언 아서',
                      style: TextStyle(
                        color: Colors.amberAccent,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    '강적 [동화형 올트리트] 출현!',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      shadows: [Shadow(blurRadius: 4)],
                    ),
                  ),
                  const Text(
                    '지금 레이드 퀘스트에 도전하세요 ▶',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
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

  Widget _buildCircularQuestButton() {
    return AnimatedBuilder(
      animation: _glowAnim,
      builder: (context, child) {
        return Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.orange.withValues(alpha: _glowAnim.value * 0.75),
                blurRadius: 24,
                spreadRadius: 4,
              ),
            ],
          ),
          child: child,
        );
      },
      child: GestureDetector(
        onTap: _onQuestPressed,
        child: Container(
          width: 148,
          height: 148,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const RadialGradient(
              center: Alignment(-0.25, -0.3),
              colors: [
                Color(0xFFFF7043),
                Color(0xFFD84315),
                Color(0xFF8E0000),
              ],
            ),
            border: Border.all(color: const Color(0xFFFFD54F), width: 4),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Container(
            margin: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.amberAccent.withValues(alpha: 0.7),
                width: 1.5,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.gps_fixed,
                  color: Colors.amber.shade200,
                  size: 46,
                  shadows: const [Shadow(blurRadius: 6)],
                ),
                const SizedBox(height: 4),
                const Text(
                  '퀘스트',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                    shadows: [
                      Shadow(blurRadius: 6, offset: Offset(1, 2)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // 로비 우측 현재 덱 요약
  Widget _buildDeckSummaryCard() {
    final totalCards =
        _equippedDecks.values.fold(0, (sum, deck) => sum + deck.length);
    final allReady = _equippedDecks.values.every(
      (d) =>
          d.length == 10 &&
          d.fold(0, (sum, c) => sum + c.deckCost) <= CardModel.maxDeckCost,
    );

    return GestureDetector(
      onTap: _openDeckEdit,
      child: Container(
        width: 146,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: allReady ? Colors.greenAccent : Colors.orangeAccent,
            width: 1.5,
          ),
        ),
        child: Column(
          children: [
            const Icon(Icons.style, color: Colors.amber, size: 24),
            const SizedBox(height: 4),
            const Text(
              '현재 덱 편성',
              style: TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '$totalCards / 40장 ${allReady ? '✓' : '!'}',
              style: TextStyle(
                color: allReady ? Colors.greenAccent : Colors.orangeAccent,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildArenaQuickBadge() {
    return GestureDetector(
      onTap: () => _showPrepSnack('아레나: 랭크 매칭 준비 중입니다.'),
      child: Container(
        width: 146,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF1A3A6A).withValues(alpha: 0.88),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.lightBlueAccent.withValues(alpha: 0.6)),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.emoji_events, color: Colors.amber, size: 18),
            SizedBox(width: 6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '아레나',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '준비 중',
                  style: TextStyle(color: Colors.white60, fontSize: 9),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────
  // 하단 원작 스타일 타원형 글로시 네비게이션 바
  // ─────────────────────────────────────────────
  Widget _buildBottomNav() {
    final navItems = [
      (Icons.home, '거점', true),
      (Icons.flash_on, '배틀', false),
      (Icons.directions_walk, '탐색', false),
      (Icons.style, '카드', false),
      (Icons.shopping_cart, '상점', false),
      (Icons.catching_pokemon, '뽑기', false),
      (Icons.people, '친구', false),
    ];

    return Container(
      height: 66,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.black.withValues(alpha: 0.78),
          ],
        ),
      ),
      child: Row(
        children: navItems.map((item) {
          final isActive = item.$3;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: GestureDetector(
                onTap: () {
                  if (item.$2 == '배틀') {
                    _onQuestPressed();
                  } else if (item.$2 == '카드') {
                    _openDeckEdit();
                  } else if (item.$2 != '거점') {
                    _showPrepSnack('${item.$2}: MVP 준비 중입니다.');
                  }
                },
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: isActive
                          ? [
                              const Color(0xFFFFE082),
                              const Color(0xFFFFA000),
                              const Color(0xFFE65100),
                            ]
                          : [
                              const Color(0xFF454954),
                              const Color(0xFF1A1C24),
                              const Color(0xFF0A0B0F),
                            ],
                    ),
                    border: Border.all(
                      color: isActive
                          ? const Color(0xFFFFF59D)
                          : const Color(0xFFD4AF37),
                      width: 2.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.55),
                        blurRadius: 6,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        item.$1,
                        size: 20,
                        color: isActive ? Colors.white : Colors.amber.shade200,
                      ),
                      Text(
                        item.$2,
                        style: TextStyle(
                          color: isActive ? Colors.white : Colors.amber.shade100,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          shadows: const [
                            Shadow(blurRadius: 3),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  void _showPrepSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showNoticeDialog() {
    showGameMenuDialog(
      context,
      showReturnToLobby: false,
      screenGuide: '로비 캐릭터를 터치하거나 화살표로 4직업 아서를 전환할 수 있습니다.',
    );
  }

  /// 퀘스트 / 배틀 버튼 → 보스 선택 화면으로 이동
  void _onQuestPressed() {
    SoundService().playSfx(SfxType.click);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => BossSelectionScreen(
          initialJob: _selectedLobbyJob,
        ),
      ),
    );
  }

  /// 카드 탭 / 덱 요약 → 기본 덱 편성 화면으로 이동
  void _openDeckEdit() {
    SoundService().playSfx(SfxType.click);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => RaidDeckScreen(
          initialDecks: Map.from(_equippedDecks),
          initialJob: _selectedLobbyJob,
          isFromLobby: true,
        ),
      ),
    ).then((updatedDecks) {
      if (updatedDecks != null) {
        setState(() {
          _equippedDecks.addAll(updatedDecks as Map<JobClass, List<CardModel>>);
        });
      }
    });
  }
}
