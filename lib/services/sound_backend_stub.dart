import 'package:flutter/services.dart';

/// 웹 등 dart:io 미지원 환경용 사운드 백엔드 스텁
bool get isSoundTestEnv => false;

Future<void> playPlatformWavAsset(
  String assetPath, {
  required bool isHeavy,
}) async {
  try {
    await SystemSound.play(SystemSoundType.click);
    if (isHeavy) {
      await HapticFeedback.heavyImpact();
    } else {
      await HapticFeedback.lightImpact();
    }
  } catch (_) {}
}

Future<void> startPlatformBgmAsset(String assetPath) async {}

Future<void> stopPlatformBgm() async {}
