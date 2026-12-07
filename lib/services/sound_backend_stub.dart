import 'package:flutter/services.dart';

/// 웹 등 dart:io 미지원 환경용 사운드 백엔드 스텁
bool get isSoundTestEnv => false;

Future<void> playPlatformWavAsset(
  String assetPath, {
  required bool isHeavy,
  double volume = 1.0,
}) async {
  if (volume <= 0.0) return;
  try {
    await SystemSound.play(SystemSoundType.click);
    if (isHeavy) {
      await HapticFeedback.heavyImpact();
    } else {
      await HapticFeedback.lightImpact();
    }
  } catch (_) {}
}

Future<void> startPlatformBgmAsset(
  String assetPath, {
  double volume = 1.0,
}) async {}

Future<void> setPlatformBgmVolume(double volume) async {}

Future<void> stopPlatformBgm() async {}
