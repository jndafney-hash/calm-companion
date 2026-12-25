import 'dart:convert';
import 'dart:io';

import 'package:calm_companion/core/print_helper.dart';
import 'package:calm_companion/core/report.dart';
import 'package:calm_companion/server/server.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('design links: https MakerWorld / Printables only', () {
    expect(
      designUrl('https://makerworld.com/en/models/12345-dragon'),
      isNotNull,
    );
    expect(designUrl('https://www.printables.com/model/1-hook'), isNotNull);
    for (final bad in [
      'http://makerworld.com/x',
      'https://makerworld.com.evil.io/x',
      'https://evil.io/?u=makerworld.com',
      'https://user@makerworld.com/x',
      'https://makerworld.com:8443/x',
      'https://makerworld.com/x&calc',
      'https://makerworld.com/x"y',
      'file:///C:/Windows',
      'https://makerworld.com/a b',
    ]) {
      expect(designUrl(bad), isNull, reason: bad);
    }
  });

  test('model file names and contents', () {
    expect(modelFileName('Dragon v2.3mf'), 'Dragon v2.3mf');
    expect(modelFileName(r'..\..\Windows\evil.stl'), 'evil.stl');
    expect(modelFileName('a/../b..c.STL'), 'b_c.stl');
    expect(modelFileName('run.exe'), isNull);
    expect(modelFileName('noext'), isNull);
    expect(modelFileName('my&model|x.obj'), 'my_model_x.obj');
    expect(looksLikeModel('a.3mf', 'PK\u0003\u0004'.codeUnits), isTrue);
    expect(looksLikeModel('a.3mf', 'MZ'.codeUnits), isFalse);
    expect(looksLikeModel('a.stl', 'solid x'.codeUnits), isTrue);
    expect(looksLikeModel('a.stl', List.filled(84, 0)), isTrue);
    expect(looksLikeModel('a.obj', 'MZ\u0090'.codeUnits), isFalse);
    expect(looksLikeModel('a.step', 'ISO-10303-21;'.codeUnits), isTrue);
    expect(
      studioPaths(windows: true, env: {'ProgramFiles': r'C:\PF'}).first,
      r'C:\PF\Bambu Studio\bambu-studio.exe',
    );
  });

  test('print endpoints: token, model, link', () async {
    final opened = <String>[];
    final links = <Uri>[];
    final server = CompanionServer(
      token: () => 'tok',
      name: () => 'PC',
      kind: 'windows',
      report: () async => DeviceReport(
        at: DateTime.utc(2026),
        deviceId: 'id',
        name: 'PC',
        kind: 'windows',
      ),
      print: PrintHandler(
        info: () => {'studio': true, 'canOpenLinks': true},
        openModel: (name, bytes) async {
          opened.add('$name:${bytes.length}');
          return null;
        },
        openLink: (u) async {
          links.add(u);
          return true;
        },
      ),
    );
    final port = await server.start(preferredPort: 0, loopbackOnly: true);
    final c = HttpClient();
    Future<(int, Map<String, Object?>?)> send(
      String method,
      String path,
      String? tok, [
      List<int>? body,
    ]) async {
      final req = await c.open(method, '127.0.0.1', port, path);
      if (tok != null) req.headers.set('Authorization', 'Bearer $tok');
      if (body != null) {
        req.contentLength = body.length;
        req.add(body);
      }
      final res = await req.close();
      final text = await utf8.decodeStream(res);
      return (
        res.statusCode,
        text.isEmpty ? null : (jsonDecode(text) as Map).cast<String, Object?>(),
      );
    }

    expect((await send('GET', '/v1/print', null)).$1, 401);
    expect((await send('GET', '/v1/print', 'nope')).$1, 401);
    final info = await send('GET', '/v1/print', 'tok');
    expect(info.$2!['studio'], isTrue);
    // A model: saved and opened.
    final stl = [...'solid dragon\n'.codeUnits, ...List.filled(100, 32)];
    final ok = await send(
      'POST',
      '/v1/print/model?name=Dragon.stl',
      'tok',
      stl,
    );
    expect(ok.$1, 200);
    expect(ok.$2!['ok'], isTrue);
    expect(opened, ['Dragon.stl:${stl.length}']);
    // Not a model / pretending to be one.
    expect(
      (await send('POST', '/v1/print/model?name=x.exe', 'tok', [1, 2])).$1,
      400,
    );
    expect(
      (await send(
        'POST',
        '/v1/print/model?name=x.3mf',
        'tok',
        'MZ'.codeUnits,
      )).$1,
      400,
    );
    expect(
      (await send('POST', '/v1/print/model?name=x.stl', null, stl)).$1,
      401,
    );
    expect(opened.length, 1);
    // Links.
    final l = await send(
      'POST',
      '/v1/print/link',
      'tok',
      utf8.encode(jsonEncode({'url': 'https://makerworld.com/en/models/1-x'})),
    );
    expect(l.$2!['ok'], isTrue);
    expect(links.single.host, 'makerworld.com');
    final bad = await send(
      'POST',
      '/v1/print/link',
      'tok',
      utf8.encode(jsonEncode({'url': 'https://evil.io/x'})),
    );
    expect(bad.$1, 400);
    expect(links.length, 1);
    c.close(force: true);
    await server.stop();
  });

  test('no print helper on handhelds', () async {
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
    );
    final port = await server.start(preferredPort: 0, loopbackOnly: true);
    final c = HttpClient();
    final req = await c.get('127.0.0.1', port, '/v1/print');
    req.headers.set('Authorization', 'Bearer tok');
    final res = await req.close();
    await res.drain<void>();
    expect(res.statusCode, 404);
    c.close(force: true);
    await server.stop();
  });
}
