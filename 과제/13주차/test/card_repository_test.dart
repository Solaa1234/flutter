import 'package:flutter_test/flutter_test.dart';
import 'package:test_test/models/card_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('CardRepository loads non‑empty list', () async {
    await CardRepository().load();
    final cards = CardRepository().allCards;
    expect(cards, isNotEmpty, reason: 'cards should be loaded from assets/data/cards.json');
  });
}
