import 'dart:io';

import 'fetch.dart';

/// Where else to look for a picture of an English card, best first. It is the
/// same card with the same art, printed in another language.
const pictureLanguages = ['fr', 'de', 'it', 'es'];

/// Only nice to have, so a failure never stops the day's prices.
Future<void> fetchPictures(Fetcher f, String dex) async {
  for (final lang in pictureLanguages) {
    try {
      await f.json('pictures/$lang.json', '$dex/$lang/cards', keep: const Duration(days: 7), waits: const [0, 5]);
    } catch (e) {
      stderr.writeln('  No $lang pictures: $e');
    }
  }
}

/// Gives cards with no picture of their own, here or at the shop, one from
/// [lists]. Returns how many got one.
int borrowPictures(List<List<Object?>> cards, List<List<Map>> lists) {
  final found = <Object?, Object?>{};
  for (final list in lists) {
    for (final c in list) {
      if (c['image'] != null) found.putIfAbsent(c['id'], () => c['image']);
    }
  }
  var count = 0;
  for (final c in cards) {
    if (c[6] == null && c[7] == null && found[c[0]] != null) {
      c[6] = found[c[0]];
      count++;
    }
  }
  return count;
}
