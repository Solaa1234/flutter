import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/card_model.dart';
import '../models/card_repository.dart';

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

class GameSaveService {
  GameSaveService._internal();
  static final GameSaveService _instance = GameSaveService._internal();
  factory GameSaveService() => _instance;

  static const String _keySavedDecks = 'saved_decks_v1';
  static const String _keyProtectedCards = 'protected_cards_v1';
  static const String _keyBossRecords = 'boss_records_v1';
  static const String _keySfxEnabled = 'sfx_enabled_v1';
  static const String _keyBgmEnabled = 'bgm_enabled_v1';

  bool _isLoaded = false;
  Map<JobClass, List<String>> _savedDeckIds = {};
  Set<String> _protectedCardIds = {};
  Map<String, BossClearRecord> _bossRecords = {};
  bool sfxEnabled = true;
  bool bgmEnabled = true;

  Future<void> load({bool forceReload = false}) async {
    if (_isLoaded && !forceReload) return;
    try {
      final prefs = await SharedPreferences.getInstance();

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

      final protectedList = prefs.getStringList(_keyProtectedCards);
      _protectedCardIds = protectedList != null ? protectedList.toSet() : {};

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

      sfxEnabled = prefs.getBool(_keySfxEnabled) ?? true;
      bgmEnabled = prefs.getBool(_keyBgmEnabled) ?? true;

      _isLoaded = true;
    } catch (_) {
    }
  }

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

  Future<void> saveDeck(JobClass job, List<CardModel> deck) async {
    _savedDeckIds[job] = deck.map((c) => c.id).toList();
    await _persistDecks();
  }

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

  Set<String> get protectedCardIds => Set<String>.unmodifiable(_protectedCardIds);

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

  BossClearRecord? getBossRecord(String bossIdKey) => _bossRecords[bossIdKey];

  int _rankScore(String rank) {
    if (rank.startsWith('S')) return 3;
    if (rank.startsWith('A')) return 2;
    if (rank.startsWith('B')) return 1;
    return 0;
  }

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

  Future<void> setSoundSettings({bool? sfx, bool? bgm}) async {
    if (sfx != null) sfxEnabled = sfx;
    if (bgm != null) bgmEnabled = bgm;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keySfxEnabled, sfxEnabled);
      await prefs.setBool(_keyBgmEnabled, bgmEnabled);
    } catch (_) {}
  }

  void resetInMemory() {
    _isLoaded = false;
    _savedDeckIds = {};
    _protectedCardIds = {};
    _bossRecords = {};
    sfxEnabled = true;
    bgmEnabled = true;
  }
}
