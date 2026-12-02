import 'game_save_service.dart';
import 'sound_backend.dart';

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

class SoundService {
  SoundService._internal();
  static final SoundService _instance = SoundService._internal();
  factory SoundService() => _instance;

  static const String bgmBattleAsset = 'assets/audio/bgm_battle.wav';

  bool sfxEnabled = true;
  bool bgmEnabled = true;
  bool isBgmPlaying = false;

  final List<SfxType> playedSfxLog = [];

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

  void syncFromSave() {
    final save = GameSaveService();
    sfxEnabled = save.sfxEnabled;
    bgmEnabled = save.bgmEnabled;
  }

  Future<void> toggleSfx() async {
    sfxEnabled = !sfxEnabled;
    await GameSaveService().setSoundSettings(sfx: sfxEnabled);
  }

  Future<void> toggleBgm() async {
    bgmEnabled = !bgmEnabled;
    await GameSaveService().setSoundSettings(bgm: bgmEnabled);
    if (bgmEnabled) {
      await startBattleBgm();
    } else {
      await stopBgm();
    }
  }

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

  Future<void> startBattleBgm() async {
    if (!bgmEnabled) {
      isBgmPlaying = false;
      return;
    }
    isBgmPlaying = true;
    if (isSoundTestEnv) return;
    await startPlatformBgmAsset(bgmBattleAsset);
  }

  Future<void> stopBgm() async {
    isBgmPlaying = false;
    if (isSoundTestEnv) return;
    await stopPlatformBgm();
  }

  void clearTestLog() {
    playedSfxLog.clear();
    isBgmPlaying = false;
  }
}
