import 'game_save_service.dart';
import 'sound_backend.dart';

/// 게임 내 효과음 종류
enum SfxType {
  click,
  attack,
  crit,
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

  /// GameSaveService에서 사운드 설정 동기화
  void syncFromSave() {
    final save = GameSaveService();
    sfxEnabled = save.sfxEnabled;
    bgmEnabled = save.bgmEnabled;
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
    if (!sfxEnabled) return;

    playedSfxLog.add(type);
    if (playedSfxLog.length > 50) {
      playedSfxLog.removeAt(0);
    }

    if (isSoundTestEnv) return;

    final isHeavy = type == SfxType.crit ||
        type == SfxType.partBreak ||
        type == SfxType.bossHit ||
        type == SfxType.enrageAlarm;
    await playPlatformWavAsset(assetPathFor(type), isHeavy: isHeavy);
  }

  /// 전투 배경음 루프 재생 시작
  Future<void> startBattleBgm() async {
    if (!bgmEnabled) {
      isBgmPlaying = false;
      return;
    }
    isBgmPlaying = true;
    if (isSoundTestEnv) return;
    await startPlatformBgmAsset(bgmBattleAsset);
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
