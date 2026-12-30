import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Brings back the price history published last time, so today can be added to
/// it. Fails rather than going on without it, which would lose days. Returns
/// false if none has been published yet.
Future<bool> fetchHistory(String site, File save, {List<int> waits = const [0, 5, 45, 180]}) async {
  final client = HttpClient()..userAgent = 'SleeveKitCollector/1.0';
  Future<List<int>> get(String path) async {
    Object? problem;
    for (final wait in waits) {
      await Future<void>.delayed(Duration(seconds: wait));
      try {
        final response = await (await client.getUrl(Uri.parse('$site/$path'))).close();
        final bytes = await response.fold(<int>[], (all, part) => all..addAll(part)).timeout(const Duration(seconds: 120));
        if (response.statusCode == 200) return bytes;
        problem = 'status ${response.statusCode}';
      } on Exception catch (e) {
        problem = e.runtimeType;
      }
    }
    throw StateError('Could not get the published $path ($problem)');
  }

  try {
    final manifest = jsonDecode(utf8.decode(await get('manifest.json'))) as Map;
    final history = (manifest['files'] as Map)['history'] as Map?;
    if (history == null) return false;
    final bytes = await get('${history['path']}');
    if ('${sha256.convert(bytes)}' != history['sha256']) throw StateError('The published history is damaged');
    save.parent.createSync(recursive: true);
    save.writeAsBytesSync(bytes);
    return true;
  } finally {
    client.close(force: true);
  }
}
