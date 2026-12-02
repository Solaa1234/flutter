import 'package:flutter/services.dart';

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
