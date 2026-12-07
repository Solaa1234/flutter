import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'card_model.dart';

class CardRepository {
  CardRepository._internal();
  static final CardRepository _instance = CardRepository._internal();
  factory CardRepository() => _instance;

  List<CardModel> _allCards = [];

  /// Load cards from the JSON asset. Should be called once at app startup.
  Future<void> load() async {
    if (_allCards.isNotEmpty) return;
    final jsonStr = await rootBundle.loadString('assets/data/cards.json');
    final List<dynamic> data = jsonDecode(jsonStr) as List<dynamic>;
    _allCards = data.map((e) => CardModel.fromJson(e as Map<String, dynamic>)).toList();
  }

  List<CardModel> get allCards => _allCards;
}
