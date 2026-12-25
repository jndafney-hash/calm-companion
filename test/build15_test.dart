import 'dart:convert';
import 'dart:io';

import 'package:calm_companion/core/report.dart';
import 'package:calm_companion/server/server.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('build 15: report carries setup, /v1/apps lists every app', () async {
    final server = CompanionServer(
      token: () => 'tok',
      name: () => 'Pocket',
      kind: 'android',
      report: () async => DeviceReport(
        at: DateTime.utc(2026),
        deviceId: 'id',
        name: 'Pocket',
        kind: 'android',
      ),
      setup: () => {'build': 15, 'autoUpdate': true, 'romFolders': 0},
      apps: () async => const [
        AppInfo('Dolphin', '2512', source: 'android', path: 'org.dolphin'),
        AppInfo('Files', '1.0', source: 'android', path: 'com.files'),
      ],
    );
    final port = await server.start(preferredPort: 0, loopbackOnly: true);
    final c = HttpClient();
    Future<(int, Map<String, Object?>?)> get(String path, String? tok) async {
      final req = await c.get('127.0.0.1', port, path);
      if (tok != null) req.headers.set('Authorization', 'Bearer $tok');
      final res = await req.close();
      final body = await res.transform(utf8.decoder).join();
      return (
        res.statusCode,
        body.isEmpty ? null : jsonDecode(body) as Map<String, Object?>,
      );
    }

    final (code, report) = await get('/v1/report', 'tok');
    expect(code, 200);
    expect((report!['companion'] as Map)['build'], 15);
    final (bad, _) = await get('/v1/apps', 'nope');
    expect(bad, 401);
    final (ok, apps) = await get('/v1/apps', 'tok');
    expect(ok, 200);
    expect(
      [for (final a in apps!['apps'] as List) a['name']],
      ['Dolphin', 'Files'],
    );
    c.close(force: true);
    await server.stop();
  });
}
