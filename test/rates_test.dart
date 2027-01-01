import 'dart:convert';
import 'dart:io';

import 'package:sleevekit_pipeline/fetch.dart';
import 'package:sleevekit_pipeline/rates.dart';
import 'package:test/test.dart';

void main() {
  test('the backup is used when Frankfurter is down, then the last good rates', () async {
    final folder = Directory.systemTemp.createTempSync('rates');
    var mainUp = true, backupUp = true;
    final server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((r) {
      final main = r.uri.path == '/main';
      if (main ? !mainUp : !backupUp) {
        r.response.statusCode = 503;
      } else {
        r.response.write(jsonEncode(main
            ? [{'date': '2027-01-01', 'base': 'USD', 'quote': 'PHP', 'rate': 64.2}]
            : {'result': 'success', 'base_code': 'USD', 'time_last_update_unix': 1798848000, 'rates': {'PHP': 64.5, 'XXX': 2}}));
      }
      r.response.close();
    });
    final f = Fetcher(folder), file = File('${folder.path}/rates.json'), site = 'http://127.0.0.1:${server.port}';
    Future<Map> go() async {
      for (final name in ['rates.json', 'rates_backup.json']) {
        final old = File('${folder.path}/$name');
        if (old.existsSync()) old.setLastModifiedSync(DateTime.now().subtract(const Duration(days: 2)));
      }
      await fetchRates(f, '$site/main', '$site/backup', ['PHP'], waits: [0]);
      return (jsonDecode(file.readAsStringSync()) as List).single as Map;
    }

    expect((await go())['rate'], 64.2);
    mainUp = false;
    expect(await go(), {'date': '2027-01-02', 'base': 'USD', 'quote': 'PHP', 'rate': 64.5});
    backupUp = false;
    expect((await go())['rate'], 64.5);
    expect(() => fromBackup({'result': 'success', 'base_code': 'USD', 'time_last_update_unix': 1, 'rates': {}}, ['PHP']), throwsFormatException);
    f.close();
    await server.close();
  });
}
