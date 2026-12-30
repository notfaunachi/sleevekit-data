import 'dart:convert';
import 'dart:io';

/// Downloads politely: one request at a time, a pause between them, and a
/// saved copy so nothing is asked for twice in a day.
class Fetcher {
  Fetcher(this.folder);
  final Directory folder;
  final _client = HttpClient()
    ..userAgent = 'SleeveKitCollector/1.0'
    ..connectionTimeout = const Duration(seconds: 30)
    ..idleTimeout = const Duration(seconds: 30);
  int requests = 0;

  Future<dynamic> json(String name, String url, {Duration keep = const Duration(hours: 20)}) async =>
      jsonDecode(await text(name, url, keep: keep));

  Future<String> text(String name, String url, {Duration keep = const Duration(hours: 20)}) async {
    final file = File('${folder.path}/$name');
    if (file.existsSync() && DateTime.now().difference(file.lastModifiedSync()) < keep) {
      return file.readAsString();
    }
    Object? problem;
    for (final wait in const [0, 5, 45, 180, 620]) {
      if (wait > 0) {
        stderr.writeln('  $name: $problem. Waiting ${wait}s.');
        await Future<void>.delayed(Duration(seconds: wait));
      }
      try {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        requests++;
        final response = await (await _client.getUrl(Uri.parse(url))).close();
        final body = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 120));
        if (response.statusCode == 404) throw StateError('404 for $url');
        if (response.statusCode != 200) {
          problem = 'status ${response.statusCode}';
          continue;
        }
        if (name.endsWith('.json')) jsonDecode(body);
        file.parent.createSync(recursive: true);
        final part = File('${file.path}.part');
        await part.writeAsString(body, flush: true);
        await part.rename(file.path);
        return body;
      } on StateError {
        rethrow;
      } on Exception catch (e) {
        problem = e.runtimeType;
      }
    }
    if (file.existsSync()) {
      stderr.writeln('  $name: still failing, using the last good copy.');
      return file.readAsString();
    }
    throw Exception('Could not download $url ($problem)');
  }

  void close() => _client.close();
}
