import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';

typedef _PlaySoundWNative = Int32 Function(
  Pointer<Utf16> pszSound,
  Pointer<Void> hmod,
  Uint32 fdwSound,
);
typedef _PlaySoundWDart = int Function(
  Pointer<Utf16> pszSound,
  Pointer<Void> hmod,
  int fdwSound,
);

typedef _MciSendStringWNative = Uint32 Function(
  Pointer<Utf16> lpszCommand,
  Pointer<Utf16> lpszReturnString,
  Uint32 cchReturn,
  Pointer<Void> hwndCallback,
);
typedef _MciSendStringWDart = int Function(
  Pointer<Utf16> lpszCommand,
  Pointer<Utf16> lpszReturnString,
  int cchReturn,
  Pointer<Void> hwndCallback,
);

const int _sndAsync = 0x0001;
const int _sndNoDefault = 0x0002;
const int _sndFilename = 0x00020000;

DynamicLibrary? _winmmLib;
_PlaySoundWDart? _playSoundW;
_MciSendStringWDart? _mciSendStringW;
final Map<String, String> _cachedWavPaths = {};
Timer? _bgmLoopTimer;
bool _bgmOpened = false;

/// Flutter 테스트 환경 여부 (플랫폼 오디오 플러그인/FFI 호출 방지)
bool get isSoundTestEnv => Platform.environment['FLUTTER_TEST'] == 'true';

void _ensureWinmmLoaded() {
  if (_winmmLib != null) return;
  final lib = DynamicLibrary.open('winmm.dll');
  _winmmLib = lib;
  _playSoundW = lib.lookupFunction<_PlaySoundWNative, _PlaySoundWDart>(
    'PlaySoundW',
  );
  _mciSendStringW =
      lib.lookupFunction<_MciSendStringWNative, _MciSendStringWDart>(
    'mciSendStringW',
  );
}

/// 16-bit PCM WAV 바이트 배열에 볼륨(0.0~1.0)을 적용합니다.
Uint8List _scaleWav16BitPcm(Uint8List rawBytes, double volume) {
  final clamped = volume.clamp(0.0, 1.0);
  if (clamped >= 0.99 || rawBytes.length < 44) {
    return rawBytes;
  }
  final out = Uint8List.fromList(rawBytes);
  final view = ByteData.sublistView(out);
  // 'data' 청크 탐색
  var offset = 12;
  while (offset + 8 <= out.length) {
    final chunkId = String.fromCharCodes(out.sublist(offset, offset + 4));
    final chunkSize = view.getUint32(offset + 4, Endian.little);
    final dataStart = offset + 8;
    if (chunkId == 'data') {
      final dataEnd = (dataStart + chunkSize).clamp(dataStart, out.length);
      for (var i = dataStart; i + 1 < dataEnd; i += 2) {
        final sample = view.getInt16(i, Endian.little);
        final scaled = (sample * clamped).round().clamp(-32768, 32767);
        view.setInt16(i, scaled, Endian.little);
      }
      break;
    }
    offset = dataStart + chunkSize;
  }
  return out;
}

Future<String?> _extractAssetToTemp(
  String assetPath, {
  double volume = 1.0,
}) async {
  final volPercent = (volume.clamp(0.0, 1.0) * 100).round();
  final cacheKey = '${assetPath}_v$volPercent';
  final cached = _cachedWavPaths[cacheKey];
  if (cached != null && File(cached).existsSync()) {
    return cached;
  }

  final data = await rootBundle.load(assetPath);
  final cacheDir = Directory(
    '${Directory.systemTemp.path}${Platform.pathSeparator}flutter_test_audio_cache',
  );
  if (!cacheDir.existsSync()) {
    cacheDir.createSync(recursive: true);
  }
  final baseName = assetPath.split('/').last.replaceAll('.wav', '');
  final filePath =
      '${cacheDir.path}${Platform.pathSeparator}${baseName}_v$volPercent.wav';
  final rawBytes = data.buffer.asUint8List(
    data.offsetInBytes,
    data.lengthInBytes,
  );
  final scaledBytes = _scaleWav16BitPcm(rawBytes, volume);
  final file = File(filePath);
  await file.writeAsBytes(scaledBytes, flush: true);
  _cachedWavPaths[cacheKey] = filePath;
  return filePath;
}

void _sendMci(String command) {
  final mci = _mciSendStringW;
  if (mci == null) return;
  final cmdPtr = command.toNativeUtf16();
  try {
    mci(cmdPtr, nullptr, 0, nullptr);
  } finally {
    calloc.free(cmdPtr);
  }
}

/// 효과음 WAV 에셋 재생 (Windows: winmm PlaySoundW, 모바일/기타: SystemSound + Haptic)
Future<void> playPlatformWavAsset(
  String assetPath, {
  required bool isHeavy,
  double volume = 1.0,
}) async {
  if (isSoundTestEnv || volume <= 0.0) return;

  try {
    if (Platform.isWindows) {
      _ensureWinmmLoaded();
      final wavPath = await _extractAssetToTemp(assetPath, volume: volume);
      if (wavPath == null || _playSoundW == null) return;

      final pathPtr = wavPath.toNativeUtf16();
      try {
        _playSoundW!(
          pathPtr,
          nullptr,
          _sndFilename | _sndAsync | _sndNoDefault,
        );
      } finally {
        calloc.free(pathPtr);
      }
    } else {
      await SystemSound.play(SystemSoundType.click);
      if (isHeavy) {
        await HapticFeedback.heavyImpact();
      } else {
        await HapticFeedback.lightImpact();
      }
    }
  } catch (_) {
    // 오디오 장치 부재 또는 플랫폼 오류 시 안전하게 무시
  }
}

/// 전투 BGM 루프 시작 (Windows: MCI waveaudio 반복 재생)
Future<void> startPlatformBgmAsset(
  String assetPath, {
  double volume = 1.0,
}) async {
  if (isSoundTestEnv || volume <= 0.0) return;

  try {
    if (!Platform.isWindows) return;
    _ensureWinmmLoaded();
    final wavPath = await _extractAssetToTemp(assetPath, volume: volume);
    if (wavPath == null) return;

    await stopPlatformBgm();
    _sendMci('open "$wavPath" type waveaudio alias battle_bgm');
    _bgmOpened = true;
    _sendMci('play battle_bgm from 0');

    _bgmLoopTimer = Timer.periodic(const Duration(milliseconds: 6400), (_) {
      try {
        if (_bgmOpened) {
          _sendMci('play battle_bgm from 0');
        }
      } catch (_) {}
    });
  } catch (_) {}
}

/// 전투 BGM 정지 및 리소스 해제
Future<void> stopPlatformBgm() async {
  _bgmLoopTimer?.cancel();
  _bgmLoopTimer = null;

  if (isSoundTestEnv) return;

  try {
    if (Platform.isWindows && _bgmOpened) {
      _sendMci('stop battle_bgm');
      _sendMci('close battle_bgm');
      _bgmOpened = false;
    }
  } catch (_) {
    _bgmOpened = false;
  }
}
