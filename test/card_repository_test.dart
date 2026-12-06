// Basic test to ensure CardRepository loads cards from JSON asset
import 'package:flutter_test/flutter_test.dart';
import 'package:test_test/models/card_repository.dart'; // Adjust import if necessary

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('CardRepository loads non‑empty list', () async {
    await CardRepository().load();
    final cards = CardRepository().allCards;
    expect(cards, isNotEmpty, reason: 'cards should be loaded from assets/data/cards.json');
  });
}
