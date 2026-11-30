import 'package:flutter/material.dart';

/// 상단 HUD 우측의 공용 MENU 버튼 및 게임 메뉴 다이얼로그
class GameMenuButton extends StatelessWidget {
  /// 거점(로비)으로 돌아가기 항목 표시 여부 (로비 자체에서는 false)
  final bool showReturnToLobby;

  /// 메뉴 다이얼로그가 열릴 때 선택적으로 전달할 현재 화면 안내 문구
  final String? screenGuide;

  /// 조금 더 콤팩트한 패딩 사용 여부 (덱 편성 등)
  final bool compact;

  const GameMenuButton({
    super.key,
    this.showReturnToLobby = true,
    this.screenGuide,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => showGameMenuDialog(
        context,
        showReturnToLobby: showReturnToLobby,
        screenGuide: screenGuide,
      ),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 14 : 18,
          vertical: compact ? 5 : 6,
        ),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFD54F), Color(0xFFFF8F00)],
          ),
          borderRadius: BorderRadius.circular(compact ? 16 : 18),
          border: Border.all(color: Colors.white, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Text(
          'MENU',
          style: TextStyle(
            color: const Color(0xFF3E2723),
            fontSize: compact ? 11 : 12,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.8,
          ),
        ),
      ),
    );
  }
}

/// 모든 화면의 MENU 버튼에서 공통으로 여는 시스템 메뉴 다이얼로그
Future<void> showGameMenuDialog(
  BuildContext context, {
  bool showReturnToLobby = true,
  String? screenGuide,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF22222C),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Colors.amber, width: 1.6),
      ),
      title: const Row(
        children: [
          Icon(Icons.menu_book, color: Colors.amber, size: 22),
          SizedBox(width: 8),
          Text(
            '괴리성 밀리언 아서 메뉴 (MVP)',
            style: TextStyle(
              color: Colors.amber,
              fontWeight: FontWeight.bold,
              fontSize: 17,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (screenGuide != null && screenGuide.isNotEmpty) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Colors.amber.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  screenGuide,
                  style: const TextStyle(
                    color: Colors.amberAccent,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            const Text(
              '• 레이드 보스: 동화형 올트리트 (콩나무 선파괴 + 홀/짝 패턴)\n'
              '• 덱 편성: 직업별 10장 / 최대 35 CP 제한\n'
              '• 조작 팁: 덱 편성 및 전투 중 카드를 길게 클릭하면 상세 정보를 볼 수 있습니다.',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 13,
                height: 1.5,
              ),
            ),
            if (showReturnToLobby) ...[
              const SizedBox(height: 14),
              const Divider(color: Colors.white24, height: 1),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  },
                  icon: const Icon(Icons.home, color: Colors.amberAccent, size: 18),
                  label: const Text(
                    '로비(거점)로 돌아가기',
                    style: TextStyle(
                      color: Colors.amberAccent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.amber),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (showReturnToLobby && Navigator.of(context).canPop())
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).pop();
            },
            child: const Text('이전 화면', style: TextStyle(color: Colors.white70)),
          ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('닫기', style: TextStyle(color: Colors.amber)),
        ),
      ],
    ),
  );
}
