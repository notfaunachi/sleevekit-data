// Downloads everything the app needs into pipeline/cache.
//   dart run bin/collect.dart      then      dart run bin/build.dart
import 'dart:convert';
import 'dart:io';

import 'package:sleevekit_pipeline/fetch.dart';
import 'package:sleevekit_pipeline/match.dart';
import 'package:sleevekit_pipeline/pictures.dart';
import 'package:sleevekit_pipeline/published.dart';
import 'package:sleevekit_pipeline/rates.dart';

Future<void> main() async {
  const dex = 'https://api.tcgdex.net/v2';
  const csv = 'https://tcgcsv.com/tcgplayer';
  const week = Duration(days: 7);
  final f = Fetcher(Directory('cache'));
  final map = jsonDecode(File('set_map.json').readAsStringSync()) as Map;

  for (final lang in ['en', 'ja']) {
    await f.json('$lang/sets.json', '$dex/$lang/sets');
    await f.json('$lang/cards.json', '$dex/$lang/cards');
  }
  await fetchPictures(f, dex);
  await f.json('en/pocket.json', '$dex/en/series/tcgp', keep: week);
  const currencies = ['PHP', 'CAD', 'EUR', 'GBP', 'AUD', 'CNY', 'JPY', 'KRW', 'NZD', 'DKK', 'NOK', 'SEK', 'AED', 'HKD'];
  await fetchRates(f, 'https://api.frankfurter.dev/v2/rates?base=USD&quotes=${currencies.join(',')}',
      'https://open.er-api.com/v6/latest/USD', currencies);
  final past = File('cache/history.bin.gz');
  if (!await fetchHistory('https://notfaunachi.github.io/sleevekit-data', past) && past.existsSync()) past.deleteSync();
  await f.text('updated.txt', 'https://tcgcsv.com/last-updated.txt');

  final jaCodes = {
    for (final s in await f.json('ja/sets.json', '') as List) setCode(s['id'] as String),
  };
  final byHand = {
    for (final ids in (map['ja'] as Map).values)
      for (final id in ids as List) id,
  };
  for (final (lang, category) in [('en', 3), ('ja', 85)]) {
    final groups = (await f.json('$lang/groups.json', '$csv/$category/groups'))['results'] as List;
    final wanted = [
      for (final g in groups)
        if (lang == 'en' ||
            byHand.contains(g['groupId']) ||
            jaCodes.contains(setCode('${g['abbreviation']}')))
          g['groupId'],
    ];
    print('$lang: ${wanted.length} of ${groups.length} groups');
    for (final (i, id) in wanted.indexed) {
      await f.json('$lang/products/$id.json', '$csv/$category/$id/products', keep: week);
      await f.json('$lang/prices/$id.json', '$csv/$category/$id/prices');
      if (i % 25 == 24) print('$lang: ${i + 1}/${wanted.length}');
    }
  }
  f.close();
  print('Done with ${f.requests} requests.');
}
