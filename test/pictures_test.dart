import 'package:sleevekit_pipeline/pictures.dart';
import 'package:test/test.dart';

void main() => test('only cards with no picture at all borrow one, best language first', () {
  List<Object?> card(String id, {String? image, int? product}) => [id, 0, '1', 'x', null, null, image, product, <String>[]];
  final cards = [card('a'), card('b', image: 'own'), card('c', product: 5), card('d')];
  expect(borrowPictures(cards, [
    [{'id': 'a'}, {'id': 'b', 'image': 'fr/b'}, {'id': 'c', 'image': 'fr/c'}],
    [{'id': 'a', 'image': 'de/a'}],
    [{'id': 'a', 'image': 'it/a'}],
  ]), 1);
  expect([for (final c in cards) c[6]], ['de/a', 'own', null, null]);
});
