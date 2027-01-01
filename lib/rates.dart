import 'dart:convert';
import 'dart:io';

import 'package:sleevekit_pipeline/fetch.dart';

/// ExchangeRate-API's answer in the shape of Frankfurter's, which the rest of
/// the job reads. Throws if it makes no sense.
List<Map<String, Object>> fromBackup(Map answer, Iterable<String> wanted) {
  if (answer['result'] != 'success' || answer['base_code'] != 'USD') throw const FormatException('No backup rates');
  final when = DateTime.fromMillisecondsSinceEpoch((answer['time_last_update_unix'] as int) * 1000, isUtc: true);
  final rates = answer['rates'] as Map;
  return [
    for (final c in wanted)
      if (rates[c] case final num rate when rate > 0)
        {'date': when.toIso8601String().split('T').first, 'base': 'USD', 'quote': c, 'rate': rate}
      else
        throw FormatException('No backup rate for $c'),
  ];
}

/// Saves today's exchange rates: Frankfurter's, or the backup's if it is down,
/// or else the last good ones.
Future<void> fetchRates(Fetcher f, String main, String backup, List<String> wanted, {List<int> waits = const [0, 5, 45]}) async {
  try {
    await f.json('rates.json', main, waits: waits, useOld: false);
  } on Object catch (e) {
    stderr.writeln('Frankfurter: $e. Trying the backup.');
    try {
      final answer = await f.json('rates_backup.json', backup, waits: waits, useOld: false) as Map;
      File('${f.folder.path}/rates.json')
        ..createSync(recursive: true)
        ..writeAsStringSync(jsonEncode(fromBackup(answer, wanted)));
    } on Object catch (e) {
      final old = File('${f.folder.path}/rates.json');
      if (!old.existsSync()) rethrow;
      stderr.writeln('Backup: $e. Using the last good rates.');
    }
  }
}
