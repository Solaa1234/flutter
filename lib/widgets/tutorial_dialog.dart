import 'package:flutter/material.dart';

import '../models/boss_model.dart';
import '../models/card_model.dart';
import '../screens/battle_screen.dart';
import '../services/sound_service.dart';

/// 초보 TCG 플레이어를 위한 6단계 비주얼 튜토리얼 다이얼로그를 표시합니다.
Future<void> showTcgTutorialDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => const _TcgTutorialDialog(),
  );
}

class _TutorialStepData {
  final String badge;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final List<String> bulletPoints;
  final String tipText;

  const _TutorialStepData({
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.bulletPoints,
    required this.tipText,
  });
}

class _TcgTutorialDialog extends StatefulWidget {
  const _TcgTutorialDialog();

  @override
  State<_TcgTutorialDialog> createState() => _TcgTutorialDialogState();
}

class _TcgTutorialDialogState extends State<_TcgTutorialDialog> {
  static const List<_TutorialStepData> _steps = [
    _TutorialStepData(
      badge: 'STEP 1 / 6 · 게임 소개',
      title: '4인 파티 협동 카드 레이드',
      subtitle: '처음 TCG를 접하셔도 6단계만 보면 바로 전투할 수 있습니다.',
      icon: Icons.groups,
      accentColor: Colors.amber,
      bulletPoints: [
        '용병 · 부호 · 도적 · 가희 4명의 아서가 한 팀이 되어 거대 보스와 싸웁니다.',
        '플레이어가 직접 1명을 조작하고, 나머지 3명의 동료는 AI가 함께 카드를 사용합니다.',
        '전투 중 좌측 아군 포트레이트를 클릭하면 언제든 다른 직업으로 조작을 전환할 수 있습니다.',
      ],
      tipText: '초보자 추천 직업: 공격이 직관적인 [용병] 또는 회복을 담당하는 [가희]로 시작해 보세요!',
    ),
    _TutorialStepData(
      badge: 'STEP 2 / 6 · AP와 카드 시전',
      title: 'AP(행동력)로 카드를 선택하고 전투개시!',
      subtitle: '매 턴 주어지는 AP 안에서 원하는 카드를 골라 한 번에 시전합니다.',
      icon: Icons.bolt,
      accentColor: Colors.orangeAccent,
      bulletPoints: [
        '1턴에는 3 AP로 시작하며, 매 턴 최대 AP가 +1씩 늘어나 최대 10 AP까지 사용할 수 있습니다.',
        '하단 손패 카드를 클릭하면 선택(READY)되며, 다시 클릭하면 선택이 취소됩니다.',
        '카드 선택이 끝나면 우측 하단의 [전투개시] 버튼을 눌러 모든 아군과 함께 일제히 행동합니다.',
      ],
      tipText: '카드 효과가 궁금할 땐 카드를 [우클릭], [길게 누르기], 또는 카드 우상단 [i] 버튼을 눌러 보세요.',
    ),
    _TutorialStepData(
      badge: 'STEP 3 / 6 · 속성 상성과 체인',
      title: '약점 속성(2.0x)과 체인 보너스',
      subtitle: '속성만 잘 맞춰도 피해량과 회복량이 크게 올라갑니다.',
      icon: Icons.whatshot,
      accentColor: Colors.redAccent,
      bulletPoints: [
        '속성 상성: 🔥불 > 🌪바람 > 💧물 > 🔥불 (약점 공격 시 2.0배, 역상성 시 0.5배)',
        '손패 카드 상단에 [★ 약점 2.0x] 배지가 뜬 카드를 우선 사용하면 매우 유리합니다.',
        '같은 턴에 아군과 동일한 속성의 카드를 함께 내면 [체인(Chain)]이 발동해 위력이 추가 상승합니다.',
      ],
      tipText: '전투 전 덱 편성에서 [추천 덱] 또는 [4인 약점 일괄 추천]을 누르면 보스 약점에 맞춰 자동 편성됩니다.',
    ),
    _TutorialStepData(
      badge: 'STEP 4 / 6 · 4직업 역할 가이드',
      title: '각 직업이 맡는 핵심 역할',
      subtitle: '4직업이 각자 역할에 맞는 카드를 내면 파티 생존력이 크게 높아집니다.',
      icon: Icons.shield,
      accentColor: Colors.lightBlueAccent,
      bulletPoints: [
        '⚔️ 용병 (딜러): 강력한 물리/마법 공격 카드로 보스의 부위와 본체를 격파합니다.',
        '🛡 부호 (탱커/서포터): 파티 전체 방어막을 세우고 [+1 드로우] 카드로 아군 손패를 보충합니다.',
        '🗡 도적 (디버퍼): 보스의 공격력을 깎아 파티 피해를 줄이고 약점 공격을 보조합니다.',
        '💚 가희 (힐러/버퍼): 파티 전체 HP를 회복하고 공격력 버프를 걸어 화력을 극대화합니다.',
      ],
      tipText: '부호의 [+1D] 드로우 카드가 있으면 매 턴 카드를 더 많이 뽑아 안정적으로 전투할 수 있습니다.',
    ),
    _TutorialStepData(
      badge: 'STEP 5 / 6 · 부위 파괴와 7턴 광폭화',
      title: '보스 부위를 먼저 파괴하고 7턴 전에 결판!',
      subtitle: '보스의 체력바를 클릭해 공격할 부위를 직접 지정할 수 있습니다.',
      icon: Icons.gps_fixed,
      accentColor: Colors.purpleAccent,
      bulletPoints: [
        '멀티 부위 보스(예: 올트리트, 키메라)는 상단 체력바를 클릭해 무기/방패/본체 중 타겟을 바꿀 수 있습니다.',
        '무기·방패 같은 핵심 부위를 먼저 파괴하면 보스의 위협적인 공격 패턴이 약화됩니다.',
        '7턴에 돌입하면 보스가 [광폭화]하여 공격력이 크게 증가하므로, 6~7턴 내에 결판을 내는 것이 목표입니다.',
      ],
      tipText: '상단 중앙의 보스 행동 예고(홀수 턴 물리 / 짝수 턴 마법 등)를 보고 방어 카드를 준비하세요!',
    ),
    _TutorialStepData(
      badge: 'STEP 6 / 6 · 덱 편성과 CP 50 규칙',
      title: '10장 · 50 CP 안에서 나만의 덱 만들기',
      subtitle: '일괄 편성 기능으로 원하는 카드 10장을 한 번에 고를 수 있습니다.',
      icon: Icons.style,
      accentColor: Colors.tealAccent,
      bulletPoints: [
        '각 직업은 정확히 10장의 카드로 덱을 구성하며, 편성 코스트 합계는 최대 50 CP 이하로 제한됩니다.',
        '등급별 코스트: MR(8 CP) · UR(5 CP) · SR(2 CP)',
        '덱 화면의 [일괄 편성] 버튼을 누르면 창이 닫히지 않고 연속으로 카드를 장착·해제할 수 있습니다.',
      ],
      tipText: '이 튜토리얼은 로비의 [가이드] 버튼이나 모든 화면 우측 상단 [MENU]에서 언제든 다시 볼 수 있습니다.',
    ),
  ];

  int _currentIndex = 0;

  void _goToStep(int index) {
    SoundService().playSfx(SfxType.click);
    setState(() {
      _currentIndex = index.clamp(0, _steps.length - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final step = _steps[_currentIndex];
    final isLast = _currentIndex == _steps.length - 1;

    return Dialog(
      backgroundColor: const Color(0xFF181C28),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: step.accentColor, width: 2),
      ),
      child: SizedBox(
        width: 680,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 상단 헤더: 배지 + 닫기
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: step.accentColor.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: step.accentColor.withValues(alpha: 0.75),
                      ),
                    ),
                    child: Text(
                      step.badge,
                      style: TextStyle(
                        color: step.accentColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () {
                      SoundService().playSfx(SfxType.click);
                      Navigator.of(context).pop();
                    },
                    child: const Text(
                      '건너뛰기',
                      style: TextStyle(color: Colors.white60, fontSize: 12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 제목 영역
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: step.accentColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: step.accentColor.withValues(alpha: 0.7),
                        width: 1.5,
                      ),
                    ),
                    child: Icon(step.icon, color: step.accentColor, size: 28),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          step.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          step.subtitle,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 핵심 설명 카드
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF10131C),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: step.bulletPoints
                      .map(
                        (point) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(
                                  top: 5,
                                  right: 8,
                                ),
                                child: Icon(
                                  Icons.circle,
                                  size: 7,
                                  color: step.accentColor,
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  point,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13.5,
                                    height: 1.45,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(height: 10),

              // 팁 박스
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: step.accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: step.accentColor.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.lightbulb_outline,
                      color: step.accentColor,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        step.tipText,
                        style: TextStyle(
                          color: Colors.amber.shade100,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 하단 인디케이터 + 이전/다음 버튼
              Row(
                children: [
                  Row(
                    children: List.generate(_steps.length, (i) {
                      final isActive = i == _currentIndex;
                      return GestureDetector(
                        onTap: () => _goToStep(i),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          margin: const EdgeInsets.only(right: 6),
                          width: isActive ? 22 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: isActive ? step.accentColor : Colors.white24,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      );
                    }),
                  ),
                  const Spacer(),
                  ElevatedButton.icon(
                    key: const Key('start_battle_tutorial_button'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    onPressed: () {
                      SoundService().playSfx(SfxType.click);
                      final navigator = Navigator.of(context);
                      navigator.pop();
                      navigator.push(
                        MaterialPageRoute(
                          builder: (_) => BattleScreen(
                            equippedDecks: CardModel.buildTutorialDecks(),
                            bossId: BossId.windDragon,
                            customBoss: BossModel.createTutorialDragon(),
                            isTutorialMode: true,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.sports_esports, size: 17),
                    label: const Text(
                      '실전 전투 튜토리얼',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (_currentIndex > 0)
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white30),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                      ),
                      onPressed: () => _goToStep(_currentIndex - 1),
                      child: const Text('이전'),
                    ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isLast
                          ? Colors.green.shade600
                          : step.accentColor,
                      foregroundColor: isLast ? Colors.white : Colors.black,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                    ),
                    onPressed: () {
                      SoundService().playSfx(SfxType.click);
                      if (isLast) {
                        Navigator.of(context).pop();
                      } else {
                        _goToStep(_currentIndex + 1);
                      }
                    },
                    icon: Icon(
                      isLast ? Icons.check_circle : Icons.arrow_forward,
                      size: 18,
                    ),
                    label: Text(
                      isLast ? '튜토리얼 완료' : '다음',
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
