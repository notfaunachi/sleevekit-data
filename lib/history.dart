import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Past market prices in US cents, packed small. The app reads the same format:
/// gzip of "SKH1", a length, {"dates":[...]}, then for each price its key and
/// one number a day, each stored as the change from the day before. 0 = no price.
class History {
  History(this.dates, this.rows);
  final List<String> dates;
  final Map<String, List<int>> rows;

  static History read(List<int> packed) {
    final bytes = Uint8List.fromList(gzip.decode(packed));
    if (ascii.decode(bytes.sublist(0, 4)) != 'SKH1') throw const FormatException('Not a price history');
    var at = 8 + ByteData.sublistView(bytes).getUint32(4, Endian.little);
    final dates = [for (final d in (jsonDecode(utf8.decode(bytes.sublist(8, at))) as Map)['dates'] as List) '$d'];
    final rows = <String, List<int>>{};
    while (at < bytes.length) {
      final length = bytes[at] | bytes[at + 1] << 8;
      final key = utf8.decode(bytes.sublist(at + 2, at += 2 + length));
      final row = List.filled(dates.length, 0);
      var value = 0;
      for (var i = 0; i < row.length; i++) {
        var n = 0, shift = 0, byte = 0;
        do {
          byte = bytes[at++];
          n |= (byte & 127) << shift;
          shift += 7;
        } while (byte > 127);
        row[i] = value += n.isEven ? n >> 1 : -((n + 1) >> 1);
      }
      rows[key] = row;
    }
    return History(dates, rows);
  }

  List<int> pack() {
    final out = BytesBuilder(copy: false);
    final head = utf8.encode(jsonEncode({'dates': dates}));
    out.add(ascii.encode('SKH1'));
    out.add((ByteData(4)..setUint32(0, head.length, Endian.little)).buffer.asUint8List());
    out.add(head);
    for (final key in rows.keys.toList()..sort()) {
      final name = utf8.encode(key);
      out.add([name.length & 255, name.length >> 8, ...name]);
      var before = 0;
      final line = <int>[];
      for (final value in rows[key]!) {
        final change = value - before;
        before = value;
        var n = change >= 0 ? change << 1 : (-change << 1) - 1;
        while (n > 127) {
          line.add(n & 127 | 128);
          n >>= 7;
        }
        line.add(n);
      }
      out.add(line);
    }
    return GZipCodec(level: 9).encode(out.takeBytes());
  }

  /// Adds a day, replacing that day if it's already there, and thins old days.
  History plus(String date, Map<String, int> prices) {
    final days = {...dates, date}.toList()..sort();
    final keep = daysToKeep(days);
    final rows = <String, List<int>>{};
    for (final key in {...this.rows.keys, ...prices.keys}) {
      final old = this.rows[key];
      final row = [
        for (final d in keep)
          d == date ? prices[key] ?? 0 : old == null ? 0 : old[dates.indexOf(d)],
      ];
      if (row.any((v) => v > 0)) rows[key] = row;
    }
    return History(keep, rows);
  }
}

/// Every day for a month, one a week for half a year, then one a month.
List<String> daysToKeep(List<String> days) {
  final last = DateTime.parse('${days.last}T00:00:00Z');
  final seen = <String>{};
  return [
    for (final d in days)
      if (seen.add(() {
        final day = DateTime.parse('${d}T00:00:00Z');
        final age = last.difference(day).inDays;
        if (age <= 31) return d;
        if (age <= 190) return 'w${day.millisecondsSinceEpoch ~/ 604800000}';
        return d.substring(0, 7);
      }()))
        d,
  ];
}
