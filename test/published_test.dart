import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:sleevekit_pipeline/published.dart';
import 'package:test/test.dart';

void main() {
  test('gets the last history, and stops if it is missing or damaged', () async {
    final folder = Directory.systemTemp.createTempSync('published');
    final save = File('${folder.path}/history.bin.gz');
    final bytes = [1, 2, 3];
    var files = <String, Object>{};
    Object? body = bytes;
    final server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((r) {
      if (r.uri.path == '/manifest.json') {
        r.response.write(jsonEncode({'files': files}));
      } else if (body == null) {
        r.response.statusCode = 503;
      } else {
        r.response.add(body as List<int>);
      }
      r.response.close();
    });
    Future<bool> go() => fetchHistory('http://127.0.0.1:${server.port}', save, waits: [0, 0]);

    expect(await go(), isFalse);
    expect(save.existsSync(), isFalse);
    files = {'history': {'path': 'data/h.bin.gz', 'sha256': '${sha256.convert(bytes)}'}};
    expect(await go(), isTrue);
    expect(save.readAsBytesSync(), bytes);
    body = [9];
    await expectLater(go(), throwsStateError);
    body = null;
    await expectLater(go(), throwsStateError);
    expect(save.readAsBytesSync(), bytes);
    await server.close(force: true);
    folder.deleteSync(recursive: true);
  });
}
