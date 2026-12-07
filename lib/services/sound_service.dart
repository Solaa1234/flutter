import 'dart:async';

import '../models/card_model.dart';
import 'game_save_service.dart';
import 'sound_backend.dart';

/// 게임 내 효과음 종류
enum SfxType {
  click,
  attack,
  crit,
  buff,
  heal,
  debuff,
  buffHeal,
  partBreak,
  bossHit,
  enrageAlarm,
  victory,
  defeat,
}

/// 로컬 WAV 에셋 기반 오디오 재생 및 설정 관리 싱글톤 서비스
class SoundService {
  SoundService._internal();
  static final SoundService _instance = SoundService._internal();
  factory SoundService() => _instance;

  static const String bgmBattleAsset = 'assets/audio/bgm_battle.wav';

  bool sfxEnabled = true;
  bool bgmEnabled = true;
  double sfxVolume = 0.8;
  double bgmVolume = 0.7;
  bool isBgmPlaying = false;

  /// 테스트 검증용 최근 효과음 재생 로그 (최대 50건 유지)
  final List<SfxType> playedSfxLog = [];

  /// SfxType에 매핑되는 오디오 에셋 경로 반환
  static String assetPathFor(SfxType type) {
    switch (type) {
      case SfxType.click:
        return 'assets/audio/sfx_click.wav';
      case SfxType.attack:
        return 'assets/audio/sfx_attack.wav';
      case SfxType.crit:
        return 'assets/audio/sfx_crit.wav';
      case SfxType.buff:
        return 'assets/audio/sfx_buff.wav';
      case SfxType.heal:
        return 'assets/audio/sfx_buff_heal.wav';
      case SfxType.debuff:
        return 'assets/audio/sfx_debuff.wav';
      case SfxType.buffHeal:
        return 'assets/audio/sfx_buff_heal.wav';
      case SfxType.partBreak:
        return 'assets/audio/sfx_part_break.wav';
      case SfxType.bossHit:
        return 'assets/audio/sfx_boss_hit.wav';
      case SfxType.enrageAlarm:
        return 'assets/audio/sfx_enrage_alarm.wav';
      case SfxType.victory:
        return 'assets/audio/sfx_victory.wav';
      case SfxType.defeat:
        return 'assets/audio/sfx_defeat.wav';
    }
  }

  /// 카드 유형(공격·버프·힐·디버프)에 대응하는 기본 효과음 반환
  static SfxType sfxTypeForCard(CardModel card) {
    if (card.isDefenseCard || card.isSelfBuffCard) return SfxType.buff;
    if (card.isHealCard) return SfxType.heal;
    if (card.isDebuffCard) return SfxType.debuff;
    return SfxType.attack;
  }

  /// GameSaveService에서 사운드 설정 동기화
  void syncFromSave() {
    final save = GameSaveService();
    sfxEnabled = save.sfxEnabled;
    bgmEnabled = save.bgmEnabled;
    sfxVolume = save.sfxVolume;
    bgmVolume = save.bgmVolume;
  }

  /// 효과음 볼륨(0.0~1.0) 세부 조정
  Future<void> setSfxVolume(double volume) async {
    sfxVolume = volume.clamp(0.0, 1.0);
    await GameSaveService().setSoundSettings(sfxVol: sfxVolume);
  }

  /// 배경음 볼륨(0.0~1.0)을 디스크 저장 없이 실시간 반영 (슬라이더 드래그 중 사용)
  void setBgmVolumeLive(double volume) {
    bgmVolume = volume.clamp(0.0, 1.0);
    if (bgmEnabled && isBgmPlaying && !isSoundTestEnv) {
      unawaited(setPlatformBgmVolume(bgmVolume));
    }
  }

  /// 배경음 볼륨(0.0~1.0) 세부 조정 (처음부터 재시작하지 않고 실시간 볼륨만 반영)
  Future<void> setBgmVolume(double volume) async {
    bgmVolume = volume.clamp(0.0, 1.0);
    await GameSaveService().setSoundSettings(bgmVol: bgmVolume);
    if (bgmEnabled && isBgmPlaying) {
      if (!isSoundTestEnv) {
        await setPlatformBgmVolume(bgmVolume);
      }
    }
  }

  /// 효과음 ON/OFF 전환
  Future<void> toggleSfx() async {
    sfxEnabled = !sfxEnabled;
    await GameSaveService().setSoundSettings(sfx: sfxEnabled);
  }

  /// 배경음 ON/OFF 전환
  Future<void> toggleBgm() async {
    bgmEnabled = !bgmEnabled;
    await GameSaveService().setSoundSettings(bgm: bgmEnabled);
    if (bgmEnabled) {
      await startBattleBgm();
    } else {
      await stopBgm();
    }
  }

  /// 전체 사운드(SFX + BGM) 통합 음소거 토글
  Future<void> toggleAllSound() async {
    final anyEnabled = sfxEnabled || bgmEnabled;
    final nextState = !anyEnabled;
    sfxEnabled = nextState;
    bgmEnabled = nextState;
    await GameSaveService().setSoundSettings(sfx: nextState, bgm: nextState);
    if (nextState) {
      await startBattleBgm();
    } else {
      await stopBgm();
    }
  }

  /// 효과음 재생
  Future<void> playSfx(SfxType type) async {
    if (!sfxEnabled || sfxVolume <= 0.0) return;

    playedSfxLog.add(type);
    if (playedSfxLog.length > 50) {
      playedSfxLog.removeAt(0);
    }

    if (isSoundTestEnv) return;

    final isHeavy = type == SfxType.crit ||
        type == SfxType.partBreak ||
        type == SfxType.bossHit ||
        type == SfxType.enrageAlarm;
    await playPlatformWavAsset(
      assetPathFor(type),
      isHeavy: isHeavy,
      volume: sfxVolume,
    );
  }

  /// 전투 배경음 루프 재생 시작
  Future<void> startBattleBgm() async {
    if (!bgmEnabled) {
      isBgmPlaying = false;
      return;
    }
    isBgmPlaying = true;
    if (isSoundTestEnv) return;
    await startPlatformBgmAsset(bgmBattleAsset, volume: bgmVolume);
  }

  /// 배경음 정지
  Future<void> stopBgm() async {
    isBgmPlaying = false;
    if (isSoundTestEnv) return;
    await stopPlatformBgm();
  }

  /// 테스트용 재생 로그 및 상태 초기화
  void clearTestLog() {
    playedSfxLog.clear();
    isBgmPlaying = false;
  }
}
