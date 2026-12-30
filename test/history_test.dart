import 'package:sleevekit_pipeline/history.dart';
import 'package:test/test.dart';

void main() {
  test('packs, reads back, adds a day and replaces the same day', () {
    var h = History([], {}).plus('2026-12-01', {'a|Normal': 12, 'é|Holo': 900000});
    h = h.plus('2026-12-02', {'a|Normal': 10}).plus('2026-12-02', {'a|Normal': 11});
    final back = History.read(h.pack());
    expect(back.dates, ['2026-12-01', '2026-12-02']);
    expect(back.rows, {'a|Normal': [12, 11], 'é|Holo': [900000, 0]});
  });
  test('old days are thinned, and thinning again changes nothing', () {
    final days = [for (var i = 800; i >= 0; i--)
      DateTime.utc(2026, 12, 29).subtract(Duration(days: i)).toIso8601String().substring(0, 10)];
    final keep = daysToKeep(days);
    expect(keep.length, lessThan(85));
    expect(keep.sublist(keep.length - 32), days.sublist(days.length - 32));
    expect(daysToKeep(keep), keep);
  });
}
