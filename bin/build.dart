// Pairs cards with prices from pipeline/cache and writes pipeline/out, plus
// the compressed starter copy the app ships with (assets/data).
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:sleevekit_pipeline/pictures.dart';
import 'package:sleevekit_pipeline/history.dart';
import 'package:sleevekit_pipeline/match.dart';

const _extras = [
  'trainergallery', 'galariangallery', 'shinyvault', 'classiccollection', 'radiantcollection',
];
const _plainFinish = {'Normal', 'Holofoil', 'Reverse Holofoil'};

/// The currencies the app can show, besides US dollars.
const _currencies = {
  'PHP', 'CAD', 'EUR', 'GBP', 'AUD', 'CNY', 'JPY', 'KRW', 'NZD', 'DKK', 'NOK', 'SEK', 'AED', 'HKD',
};

/// Which TCGplayer price each of ours came from, for filling in past days.
final _source = <String, List<Object?>>{};

dynamic read(String name) => jsonDecode(File('cache/$name').readAsStringSync());

String? ext(Map product, String key) {
  for (final e in product['extendedData'] as List) {
    if (e['name'] == key) return '${e['value']}';
  }
  return null;
}

void main(List<String> args) {
  final map = jsonDecode(File('set_map.json').readAsStringSync()) as Map;
  final prices = <String, List<int?>>{};
  final report = StringBuffer();
  final counts = <String, int>{};

  for (final lang in ['en', 'ja']) {
    final built = _catalog(lang, map[lang] as Map, prices, report);
    _write('catalog/$lang/cards.json', built);
    counts[lang] = (built['cards'] as List).length;
    counts['$lang sealed'] = (built['sealed'] as List).length;
  }

  final fx = read('rates.json');
  final row = (fx as List).cast<Map>().firstWhere((r) => r['quote'] == 'PHP');
  final rate = row['rate'] as num;
  final rates = {for (final r in fx.cast<Map>()) if (_currencies.contains(r['quote'])) '${r['quote']}': r['rate'] as num};
  if (rates.length != _currencies.length || rates.values.any((r) => r <= 0)) {
    throw StateError('Missing exchange rates: ${_currencies.difference(rates.keys.toSet())}');
  }
  if (rate < 30 || rate > 120) throw StateError('Odd peso rate: $rate');
  final asOf = File('cache/updated.txt').readAsStringSync().trim();
  _write('prices/raw_latest.json', {'source': 'TCGplayer', 'as_of': asOf, 'usd_cents': prices});
  _write('fx/rates_latest.json', {'date': row['date'], 'usd_php': rate, 'per_usd': rates});

  // A sudden drop means a source broke, so keep the previous files.
  final last = File('last_counts.json');
  if (last.existsSync() && !args.contains('--force')) {
    final before = (jsonDecode(last.readAsStringSync()) as Map).cast<String, int>();
    for (final MapEntry(:key, :value) in {...counts, 'prices': prices.length}.entries) {
      if (value < (before[key] ?? 0) * 0.9) {
        stderr.writeln('STOPPED: $key fell from ${before[key]} to $value. Nothing published.');
        exit(1);
      }
    }
  }
  last.writeAsStringSync(jsonEncode({...counts, 'prices': prices.length}));

  // Past prices: the published ones plus today.
  _write('price_source.json', _source);
  final past = [File('cache/history.bin.gz'), File('history_start.bin.gz')].where((f) => f.existsSync()).firstOrNull;
  final today = {for (final e in prices.entries) e.key: e.value.first!};
  final history = (past == null ? History([], {}) : History.read(past.readAsBytesSync()))
      .plus(asOf.split('T').first, today);

  // What gets published: fingerprinted files plus a list the app checks first.
  final site = Directory('out/site');
  if (site.existsSync()) site.deleteSync(recursive: true);
  Directory('out/site/data').createSync(recursive: true);
  final files = <String, Map<String, Object>>{};
  final packed = <String, List<int>>{};
  void publish(String name, List<int> bytes, String kind) {
    final hash = '${sha256.convert(bytes)}';
    final path = 'data/$name-${hash.substring(0, 12)}.$kind.gz';
    File('out/site/$path').writeAsBytesSync(bytes);
    packed['$name.$kind'] = bytes;
    files[name] = {'path': path, 'sha256': hash, 'bytes': bytes.length};
  }

  for (final (from, name) in [
    ('catalog/en/cards.json', 'cards_en'),
    ('catalog/ja/cards.json', 'cards_ja'),
    ('prices/raw_latest.json', 'prices'),
    ('fx/rates_latest.json', 'fx'),
  ]) {
    publish(name, GZipCodec(level: 9).encode(File('out/$from').readAsBytesSync()), 'json');
  }
  publish('history', history.pack(), 'bin');
  final together = sha256.convert(utf8.encode(files.values.map((f) => f['sha256']).join()));
  final version = '$asOf|${'$together'.substring(0, 12)}';
  File('out/site/manifest.json')
      .writeAsStringSync(jsonEncode({'format': 1, 'version': version, 'files': files}));

  // The starter copy, when this runs inside the app's project.
  if (File('../pubspec.yaml').existsSync()) {
    final assets = Directory('../assets/data')..createSync(recursive: true);
    packed.forEach((name, bytes) => File('${assets.path}/$name.gz').writeAsBytesSync(bytes));
    File('${assets.path}/version.txt').writeAsStringSync(version);
  }
  File('out/report.txt').writeAsStringSync('$report');
  print('$counts, ${prices.length} prices, ${history.dates.length} days, rate $rate, as of $asOf');
}

/// TCGCSV fills unknown release dates with the day it last updated.
String? _date(Map group) {
  final date = '${group['publishedOn']}'.split('T').first;
  final filler = File('cache/updated.txt').readAsStringSync().split('T').first;
  return date == filler ? null : date;
}

void _write(String name, Object data) {
  final file = File('out/$name')..parent.createSync(recursive: true);
  file.writeAsStringSync(jsonEncode(data));
  if (file.lengthSync() > 25 * 1024 * 1024) throw StateError('$name is over 25 MiB');
}

Map<String, Object> _catalog(
  String lang, Map byHand, Map<String, List<int?>> prices, StringBuffer report,
) {
  final pocket = {for (final s in (read('en/pocket.json')['sets'] as List)) s['id']};
  final sets = [
    for (final s in read('$lang/sets.json') as List)
      if (!pocket.contains(s['id'])) s as Map,
  ];
  final groups = (read('$lang/groups.json')['results'] as List).cast<Map>();
  final names = {
    for (final s in read('en/sets.json') as List)
      if (!pocket.contains(s['id'])) plain('${s['name']}'),
  };

  List<Map> groupsFor(Map set) {
    final hand = byHand[set['id']] as List?;
    if (hand != null) return groups.where((g) => hand.contains(g['groupId'])).toList();
    if (lang == 'ja') {
      return groups.where((g) => setCode('${g['abbreviation']}') == setCode('${set['id']}')).toList();
    }
    final name = plain('${set['name']}');
    return groups.where((g) {
      for (final title in {plain(groupTitle('${g['name']}')), plain('${g['name']}')}) {
        if (title == name) return true;
        if (title.startsWith(name) && !names.contains(title) && _extras.contains(title.substring(name.length))) {
          return true;
        }
      }
      return false;
    }).toList();
  }

  final cardsBySet = <String, List<Map>>{};
  for (final c in (read('$lang/cards.json') as List).cast<Map>()) {
    final id = '${c['id']}', local = '${c['localId']}';
    if (id.length <= local.length) continue;
    cardsBySet.putIfAbsent(id.substring(0, id.length - local.length - 1), () => []).add(c);
  }

  final outSets = <List<Object?>>[], outCards = <List<Object?>>[], sealed = <List<Object?>>[];
  final english = <String, Map<String, int>>{};
  final usedGroups = <Object?>{};
  var priced = 0, matched = 0;

  for (final set in sets) {
    final cards = cardsBySet[set['id']] ?? const [];
    if (cards.isEmpty) continue;
    final mine = groupsFor(set);
    final byNumber = <String, List<Map>>{};
    final priceOf = <Object?, List<Map>>{};
    final setIndex = outSets.length;
    String? released;
    for (final g in mine) {
      final file = File('cache/$lang/products/${g['groupId']}.json');
      if (!file.existsSync()) continue;
      usedGroups.add(g['groupId']);
      final date = _date(g);
      if (date != null && (released == null || date.compareTo(released) < 0)) released = date;
      for (final p in (read('$lang/prices/${g['groupId']}.json')['results'] as List).cast<Map>()) {
        priceOf.putIfAbsent(p['productId'], () => []).add(p);
      }
      for (final p in (read('$lang/products/${g['groupId']}.json')['results'] as List).cast<Map>()) {
        final number = ext(p, 'Number');
        if (number != null) byNumber.putIfAbsent(cardNumber(number), () => []).add(p);
      }
    }
    // English sets are listed in order, so the one before is a fair guess.
    if (released == null && lang == 'en' && outSets.isNotEmpty) released = outSets.last[3] as String?;
    final groupName = mine.isEmpty ? null : groupTitle('${mine.first['name']}');
    outSets.add([set['id'], set['name'], if (lang == 'ja') groupName else null, released,
        (set['cardCount'] as Map)['official']]);

    var setMatched = 0;
    for (final card in cards) {
      final found = [
        for (final p in byNumber[cardNumber('${card['localId']}')] ?? const <Map>[])
          if (lang == 'ja' || sameName('${card['name']}', '${p['name']}')) p,
      ];
      // The ordinary print first, then ones marked "(Master Ball Pattern)".
      found.sort((a, b) => '${a['name']}'.length.compareTo('${b['name']}'.length));
      final finishes = <String>[];
      for (final (i, p) in found.indexed) {
        final words = productNote('${p['name']}');
        final note = i == 0 && !isSpecialPrint(words) ? null : words ?? '';
        if (note == '') continue;
        for (final price in priceOf[p['productId']] ?? const <Map>[]) {
          final kind = '${price['subTypeName']}';
          final finish = note == null ? kind : (kind == 'Normal' ? note : '$note $kind');
          if (finishes.contains(finish)) continue;
          finishes.add(finish);
          final market = cents(price['marketPrice']);
          if (market != null) {
            prices['${card['id']}|$finish${lang == 'ja' ? '|ja' : ''}'] =
                [market, cents(price['lowPrice']), cents(price['midPrice']), cents(price['highPrice'])];
            _source['${card['id']}|$finish${lang == 'ja' ? '|ja' : ''}'] = [p['productId'], kind];
          }
        }
      }
      finishes.sort((a, b) => (_plainFinish.contains(a) ? 0 : 1) - (_plainFinish.contains(b) ? 0 : 1));
      String? nameEn;
      if (found.isNotEmpty) {
        setMatched++;
        if (lang == 'ja') {
          nameEn = productTitle('${found.first['name']}');
          final seen = english.putIfAbsent('${card['name']}', () => {});
          seen[nameEn] = (seen[nameEn] ?? 0) + 1;
        }
      }
      if (finishes.any((x) => prices.containsKey('${card['id']}|$x${lang == 'ja' ? '|ja' : ''}'))) priced++;
      outCards.add([card['id'], setIndex, '${card['localId']}', card['name'], nameEn,
        found.isEmpty ? null : ext(found.first, 'Rarity'), card['image'],
        found.isEmpty ? null : found.first['productId'], finishes]);
    }
    matched += setMatched;
    report.writeln('$lang ${set['id']} ${set['name']}: $setMatched/${cards.length} '
        '${mine.isEmpty ? 'NO GROUP' : mine.map((g) => g['name']).join(' + ')}');
  }

  if (lang == 'en') {
    final lists = [
      for (final l in pictureLanguages)
        if (File('cache/pictures/$l.json').existsSync()) (read('pictures/$l.json') as List).cast<Map>(),
    ];
    print('en: ${borrowPictures(outCards, lists)} pictures from other languages');
  }

  // A Japanese name seen in a matched set also names that card elsewhere.
  if (lang == 'ja') {
    for (final c in outCards) {
      final seen = english[c[3]];
      // If this name is nearly always another card, the numbers don't line up.
      if (c[7] != null && nameConflicts('${c[4]}', seen!)) {
        for (final finish in c[8] as List) {
          prices.remove('${c[0]}|$finish|ja');
        }
        report.writeln('ja DROPPED ${c[0]} ${c[3]} / ${c[4]}');
        c[4] = c[5] = c[7] = null;
        c[8] = <String>[];
      }
      if (c[4] == null && seen != null) {
        c[4] = (seen.entries.toList()..sort((a, b) => b.value - a.value)).first.key;
      }
    }
  }

  for (final g in groups) {
    final file = File('cache/$lang/products/${g['groupId']}.json');
    if (!file.existsSync()) continue;
    if (!usedGroups.contains(g['groupId'])) report.writeln('$lang UNUSED GROUP ${g['groupId']} ${g['name']}');
    final priceOf = {
      for (final p in (read('$lang/prices/${g['groupId']}.json')['results'] as List).cast<Map>()) p['productId']: p,
    };
    for (final p in (read('$lang/products/${g['groupId']}.json')['results'] as List).cast<Map>()) {
      final name = '${p['name']}';
      if (ext(p, 'Number') != null || ext(p, 'Rarity') != null || name.startsWith('Code Card')) continue;
      final price = priceOf[p['productId']];
      final market = cents(price?['marketPrice']);
      if (market == null) continue;
      prices['tp-${p['productId']}|Sealed'] = [market, cents(price!['lowPrice']), cents(price['midPrice']), cents(price['highPrice'])];
      _source['tp-${p['productId']}|Sealed'] = [p['productId'], price['subTypeName']];
      sealed.add([p['productId'], name, groupTitle('${g['name']}'), _date(g) ?? '']);
    }
  }
  print('$lang: ${outSets.length} sets, ${outCards.length} cards, $matched matched, $priced priced, ${sealed.length} sealed');
  return {'language': lang, 'sets': outSets, 'cards': outCards, 'sealed': sealed};
}
