import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/card_model.dart';
import '../models/card_repository.dart';

/// 보스별 최고 클리어 기록 모델
class BossClearRecord {
  final String bestRank;
  final int bestTurns;
  final int clearCount;

  const BossClearRecord({
    required this.bestRank,
    required this.bestTurns,
    required this.clearCount,
  });

  Map<String, dynamic> toJson() => {
        'bestRank': bestRank,
        'bestTurns': bestTurns,
        'clearCount': clearCount,
      };

  factory BossClearRecord.fromJson(Map<String, dynamic> json) {
    return BossClearRecord(
      bestRank: json['bestRank'] as String? ?? 'B RANK',
      bestTurns: (json['bestTurns'] as num?)?.toInt() ?? 99,
      clearCount: (json['clearCount'] as num?)?.toInt() ?? 1,
    );
  }
}

/// 덱 구성, 카드 보호, 보스 클리어 기록, 사운드 설정을 로컬에 저장하는 싱글톤 서비스
class GameSaveService {
  GameSaveService._internal();
  static final GameSaveService _instance = GameSaveService._internal();
  factory GameSaveService() => _instance;

  static const String _keySavedDecks = 'saved_decks_v1';
  static const String _keyProtectedCards = 'protected_cards_v1';
  static const String _keyBossRecords = 'boss_records_v1';
  static const String _keySfxEnabled = 'sfx_enabled_v1';
  static const String _keyBgmEnabled = 'bgm_enabled_v1';
  static const String _keySfxVolume = 'sfx_volume_v1';
  static const String _keyBgmVolume = 'bgm_volume_v1';
  static const String _keyTutorialSeen = 'tutorial_seen_v1';
  static const String _keyBattleTipSeen = 'battle_tip_seen_v1';

  bool _isLoaded = false;
  Map<JobClass, List<String>> _savedDeckIds = {};
  Set<String> _protectedCardIds = {};
  Map<String, BossClearRecord> _bossRecords = {};
  bool sfxEnabled = true;
  bool bgmEnabled = true;
  double sfxVolume = 0.8;
  double bgmVolume = 0.7;
  bool tutorialSeen = false;
  bool battleTipSeen = false;

  /// 로컬 저장소 로드 완료 여부
  bool get isLoaded => _isLoaded;

  /// 로컬 저장소에서 데이터를 불러옵니다. (실패 시 인메모리 기본값 유지)
  Future<void> load({bool forceReload = false}) async {
    if (_isLoaded && !forceReload) return;
    try {
      final prefs = await SharedPreferences.getInstance();

      // 1. 저장된 4직업 덱 ID 복원
      final decksRaw = prefs.getString(_keySavedDecks);
      if (decksRaw != null && decksRaw.isNotEmpty) {
        final decoded = jsonDecode(decksRaw) as Map<String, dynamic>;
        final restoredDecks = <JobClass, List<String>>{};
        for (final job in JobClass.values) {
          final list = decoded[job.name];
          if (list is List) {
            restoredDecks[job] = list.map((e) => e.toString()).toList();
          }
        }
        _savedDeckIds = restoredDecks;
      } else {
        _savedDeckIds = {};
      }

      // 2. 보호 카드 ID 복원
      final protectedList = prefs.getStringList(_keyProtectedCards);
      _protectedCardIds = protectedList != null ? protectedList.toSet() : {};

      // 3. 보스 클리어 기록 복원
      final recordsRaw = prefs.getString(_keyBossRecords);
      if (recordsRaw != null && recordsRaw.isNotEmpty) {
        final decoded = jsonDecode(recordsRaw) as Map<String, dynamic>;
        final restoredRecords = <String, BossClearRecord>{};
        decoded.forEach((key, value) {
          if (value is Map<String, dynamic>) {
            restoredRecords[key] = BossClearRecord.fromJson(value);
          } else if (value is Map) {
            restoredRecords[key] = BossClearRecord.fromJson(
              Map<String, dynamic>.from(value),
            );
          }
        });
        _bossRecords = restoredRecords;
      } else {
        _bossRecords = {};
      }

      // 4. 사운드 및 튜토리얼 확인 여부 복원
      sfxEnabled = prefs.getBool(_keySfxEnabled) ?? true;
      bgmEnabled = prefs.getBool(_keyBgmEnabled) ?? true;
      sfxVolume = (prefs.getDouble(_keySfxVolume) ?? 0.8).clamp(0.0, 1.0);
      bgmVolume = (prefs.getDouble(_keyBgmVolume) ?? 0.7).clamp(0.0, 1.0);
      tutorialSeen = prefs.getBool(_keyTutorialSeen) ?? false;
      battleTipSeen = prefs.getBool(_keyBattleTipSeen) ?? false;

      _isLoaded = true;
    } catch (_) {
      // 테스트 환경 또는 플러그인 미지원 환경에서는 안전하게 기본값 유지
    }
  }

  /// 저장된 직업별 10장 덱을 CardRepository에서 복원합니다. (10장이 온전치 않으면 null 반환)
  List<CardModel>? getSavedDeck(JobClass job) {
    final ids = _savedDeckIds[job];
    if (ids == null || ids.length != 10) return null;

    final allCards = CardRepository().allCards;
    if (allCards.isEmpty) return null;

    final byId = <String, CardModel>{
      for (final card in allCards) card.id: card,
    };

    final restored = <CardModel>[];
    for (final id in ids) {
      final found = byId[id];
      if (found == null) return null;
      restored.add(found);
    }
    return restored;
  }

  /// 특정 직업의 덱 저장
  Future<void> saveDeck(JobClass job, List<CardModel> deck) async {
    _savedDeckIds[job] = deck.map((c) => c.id).toList();
    await _persistDecks();
  }

  /// 4직업 전체 덱 일괄 저장
  Future<void> saveAllDecks(Map<JobClass, List<CardModel>> decks) async {
    for (final entry in decks.entries) {
      _savedDeckIds[entry.key] = entry.value.map((c) => c.id).toList();
    }
    await _persistDecks();
  }

  Future<void> _persistDecks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final map = <String, List<String>>{
        for (final entry in _savedDeckIds.entries) entry.key.name: entry.value,
      };
      await prefs.setString(_keySavedDecks, jsonEncode(map));
    } catch (_) {}
  }

  /// 보호(잠금)된 카드 ID 집합 (읽기 전용 뷰)
  Set<String> get protectedCardIds => Set<String>.unmodifiable(_protectedCardIds);

  /// 카드 보호 상태 저장
  Future<void> setCardProtected(String cardId, bool isProtected) async {
    if (isProtected) {
      _protectedCardIds.add(cardId);
    } else {
      _protectedCardIds.remove(cardId);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_keyProtectedCards, _protectedCardIds.toList());
    } catch (_) {}
  }

  /// 보스 클리어 최고 기록 조회
  BossClearRecord? getBossRecord(String bossIdKey) => _bossRecords[bossIdKey];

  int _rankScore(String rank) {
    if (rank.startsWith('S')) return 3;
    if (rank.startsWith('A')) return 2;
    if (rank.startsWith('B')) return 1;
    return 0;
  }

  /// 보스 클리어 기록 갱신 및 저장 (S > A > B, 동일 랭크 시 최소 턴 우선)
  Future<void> recordClear({
    required String bossIdKey,
    required String rank,
    required int turns,
  }) async {
    final existing = _bossRecords[bossIdKey];
    if (existing == null) {
      _bossRecords[bossIdKey] = BossClearRecord(
        bestRank: rank,
        bestTurns: turns,
        clearCount: 1,
      );
    } else {
      final newScore = _rankScore(rank);
      final oldScore = _rankScore(existing.bestRank);
      final isBetter = newScore > oldScore ||
          (newScore == oldScore && turns < existing.bestTurns);
      _bossRecords[bossIdKey] = BossClearRecord(
        bestRank: isBetter ? rank : existing.bestRank,
        bestTurns: isBetter ? turns : existing.bestTurns,
        clearCount: existing.clearCount + 1,
      );
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = <String, dynamic>{
        for (final entry in _bossRecords.entries) entry.key: entry.value.toJson(),
      };
      await prefs.setString(_keyBossRecords, jsonEncode(encoded));
    } catch (_) {}
  }

  /// 효과음/배경음 ON/OFF 및 세부 볼륨(0.0~1.0) 설정 저장
  Future<void> setSoundSettings({
    bool? sfx,
    bool? bgm,
    double? sfxVol,
    double? bgmVol,
  }) async {
    if (sfx != null) sfxEnabled = sfx;
    if (bgm != null) bgmEnabled = bgm;
    if (sfxVol != null) sfxVolume = sfxVol.clamp(0.0, 1.0);
    if (bgmVol != null) bgmVolume = bgmVol.clamp(0.0, 1.0);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keySfxEnabled, sfxEnabled);
      await prefs.setBool(_keyBgmEnabled, bgmEnabled);
      await prefs.setDouble(_keySfxVolume, sfxVolume);
      await prefs.setDouble(_keyBgmVolume, bgmVolume);
    } catch (_) {}
  }

  /// 로비 초보자 튜토리얼 확인 완료 저장
  Future<void> markTutorialSeen({bool seen = true}) async {
    tutorialSeen = seen;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyTutorialSeen, tutorialSeen);
    } catch (_) {}
  }

  /// 첫 전투 조작 가이드 배너 확인 완료 저장
  Future<void> markBattleTipSeen({bool seen = true}) async {
    battleTipSeen = seen;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyBattleTipSeen, battleTipSeen);
    } catch (_) {}
  }

  /// 테스트 격리를 위한 인메모리 상태 초기화
  void resetInMemory() {
    _isLoaded = false;
    _savedDeckIds = {};
    _protectedCardIds = {};
    _bossRecords = {};
    sfxEnabled = true;
    bgmEnabled = true;
    sfxVolume = 0.8;
    bgmVolume = 0.7;
    tutorialSeen = false;
    battleTipSeen = false;
  }
}
