import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'sound_settings_dialog.dart';
import 'tutorial_dialog.dart';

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
              '• 덱 편성: 직업별 10장 / 최대 50 CP 제한\n'
              '• 조작 팁: 카드 우클릭, 길게 누르기, 또는 [i] 아이콘으로 상세 정보를 볼 수 있습니다.',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 13,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  showTcgTutorialDialog(context);
                },
                icon: const Icon(Icons.school, size: 18),
                label: const Text(
                  '초보자 튜토리얼 보기',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.indigo.shade700,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const Key('menu_sound_settings_button'),
                onPressed: () {
                  Navigator.of(ctx).pop();
                  showSoundSettingsDialog(context);
                },
                icon: const Icon(
                  Icons.tune,
                  color: Colors.cyanAccent,
                  size: 18,
                ),
                label: const Text(
                  '사운드 설정 (BGM / SFX 볼륨)',
                  style: TextStyle(
                    color: Colors.cyanAccent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.cyanAccent),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const Key('menu_exit_game_button'),
                onPressed: () {
                  Navigator.of(ctx).pop();
                  showExitGameConfirmDialog(context);
                },
                icon: const Icon(
                  Icons.power_settings_new,
                  color: Colors.redAccent,
                  size: 18,
                ),
                label: const Text(
                  '게임 종료',
                  style: TextStyle(
                    color: Colors.redAccent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.redAccent),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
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

/// 게임 종료 확인 다이얼로그를 표시하고 확인 시 앱을 안전하게 종료합니다.
Future<void> showExitGameConfirmDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF1F2230),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Colors.redAccent, width: 1.5),
      ),
      title: const Row(
        children: [
          Icon(Icons.power_settings_new, color: Colors.redAccent, size: 22),
          SizedBox(width: 8),
          Text(
            '게임 종료',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 17,
            ),
          ),
        ],
      ),
      content: const Text(
        '정말 게임을 종료하시겠습니까?\n덱 구성 및 클리어 기록은 자동으로 저장되어 있습니다.',
        style: TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.45),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('취소', style: TextStyle(color: Colors.white70)),
        ),
        ElevatedButton(
          key: const Key('confirm_exit_game_button'),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.redAccent.shade700,
            foregroundColor: Colors.white,
          ),
          onPressed: () {
            Navigator.of(ctx).pop();
            if (!kIsWeb && Platform.environment['FLUTTER_TEST'] == 'true') {
              return;
            }
            SystemNavigator.pop();
            if (!kIsWeb &&
                (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
              exit(0);
            }
          },
          child: const Text(
            '종료하기',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
  );
}
