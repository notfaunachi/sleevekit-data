import 'package:sleevekit_pipeline/match.dart';
import 'package:test/test.dart';

void main() {
  test('card numbers line up between the two sites', () {
    expect(cardNumber('007/165'), '7');
    expect(cardNumber('TG06/TG30'), cardNumber('TG06'));
    expect(cardNumber('SWSH001'), 'SWSH1');
    expect(cardNumber('%3F'), '?');
    expect(cardNumber('100'), '100');
  });
  test('names need to agree', () {
    expect(sameName('Lugia VSTAR', 'Lugia VSTAR'), isTrue);
    expect(sameName('Charizard ex', 'Charizard ex - 199/165'), isTrue);
    expect(sameName('Pokémon Center Lady', 'Pokemon Center Lady (Full Art)'), isTrue);
    expect(sameName('Mew', 'Mewtwo'), isFalse);
    expect(sameName('Pikachu', 'Raichu'), isFalse);
  });
  test('notes in brackets are kept, numbers are not', () {
    expect(productNote('Pikachu (Master Ball Pattern)'), 'Master Ball Pattern');
    expect(productNote('Pikachu (25)'), isNull);
  });
  test('no price is never zero', () {
    expect(cents(0), isNull);
    expect(cents(null), isNull);
    expect(cents(8.25), 825);
  });
  test('stamped prints are kept apart', () {
    expect(isSpecialPrint('Prerelease'), isTrue);
    expect(isSpecialPrint('Full Art'), isFalse);
    expect(isSpecialPrint(null), isFalse);
    expect(setCode('SM3+'), setCode('SM3p'));
  });
  test('a card that is nearly always another card is refused', () {
    final seen = {'Exeggcute': 9, 'Boltund': 1};
    expect(nameConflicts('Boltund', seen), isTrue);
    expect(nameConflicts('Exeggcute', seen), isFalse);
    expect(nameConflicts('Boltund', {'Boltund': 1}), isFalse);
  });
}
