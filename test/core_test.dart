import 'dart:convert';
import 'dart:io';

import 'package:calm_companion/collect/collector.dart' show isSteamTool;
import 'package:calm_companion/collect/linux_info.dart';
import 'package:calm_companion/collect/roms.dart';
import 'package:calm_companion/core/pairing.dart';
import 'package:calm_companion/core/report.dart';
import 'package:calm_companion/core/vdf.dart';
import 'package:calm_companion/server/server.dart';
import 'package:flutter_test/flutter_test.dart';

String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

void main() {
  test('Steam library folders and an installed game', () {
    expect(steamLibraryPaths(fixture('libraryfolders.vdf')), [
      '/home/deck/.local/share/Steam',
      '/run/media/mmcblk0p1',
    ]);
    final m = steamManifest(fixture('appmanifest_1245620.acf'))!;
    expect(m.id, '1245620');
    expect(m.title, 'ELDEN RING');
    expect(m.installed, isTrue);
    expect(m.sizeMb, 61000);
    expect(isSteamTool('Proton Experimental'), isTrue);
    expect(isSteamTool('ELDEN RING'), isFalse);
  });

  test('old-style library list', () {
    expect(steamLibraryPaths('"LibraryFolders" { "1" "D:\\\\SteamLibrary" }'), [
      r'D:\SteamLibrary',
    ]);
  });

  test('Linux files: os-release, CPU, memory, disks', () {
    final os = parseOsRelease(
      'NAME="SteamOS"\nID=steamos\nVERSION_ID=3.6.19\n',
    );
    expect(os['ID'], 'steamos');
    expect(os['NAME'], 'SteamOS');
    expect(
      cpuModel('processor : 0\nmodel name : AMD Custom APU 0932\n'),
      'AMD Custom APU 0932',
    );
    expect(
      cpuModel('Processor : AArch64\nHardware : sun50iw10\n'),
      'sun50iw10',
    );
    expect(memTotalMb('MemTotal:       16123456 kB\n'), 15746);
    final df = parseDf(
      'Filesystem 1024-blocks Used Available Capacity Mounted on\n'
      '/dev/nvme0n1p8 950000000 500000000 450000000 53% /home\n'
      '/dev/nvme0n1p8 950000000 500000000 450000000 53% /var\n'
      'tmpfs 8000000 0 8000000 0% /tmp\n'
      '/dev/mmcblk0p1 500000000 100000000 400000000 20% /run/media/mmcblk0p1\n'
      '/dev/sdb1 500000000 100000000 400000000 20% /mnt/games\n',
    );
    expect(df.map((s) => s.mount), [
      '/home',
      '/run/media/mmcblk0p1',
      '/mnt/games',
    ]);
    expect(df.first.freeMb, (450000000 / 1024).round());
  });

  test('report survives JSON both ways', () {
    final r = DeviceReport(
      at: DateTime.utc(2026, 12, 24, 18),
      deviceId: 'abc',
      name: 'Legion Go 2',
      kind: 'windows',
      cpu: 'AMD Ryzen Z2 Extreme',
      ramMb: 32768,
      storage: const [StorageInfo('C:', 953000, 410000)],
      battery: const BatteryInfo(
        percent: 80,
        charging: true,
        healthPercent: 96,
      ),
      apps: const [AppInfo('RetroArch', '1.19.1')],
      games: const [GameInfo(source: 'steam', id: '1', title: 'Hades II')],
      roms: const [RomFolder('snes', '/roms/snes', 112, 210)],
    );
    final back = DeviceReport.fromJson(
      (jsonDecode(jsonEncode(r.toJson())) as Map).cast(),
    );
    expect(back.toJson(), r.toJson());
    expect(r.toJson()['protocol'], 1);
  });

  test('pairing link round trip; tokens', () {
    final p = Pairing(
      host: '192.168.1.20',
      port: 47823,
      token: newToken(),
      name: 'Deck',
    );
    final back = Pairing.parse(p.toUri().toString())!;
    expect(back.host, p.host);
    expect(back.port, p.port);
    expect(back.token, p.token);
    expect(back.name, 'Deck');
    expect(Pairing.parse('https://example.com'), isNull);
    expect(newToken(), isNot(newToken()));
    expect(newToken().length, 43);
    expect(tokensMatch('abc', 'abc'), isTrue);
    expect(tokensMatch('abc', 'abd'), isFalse);
    expect(tokensMatch('abc', 'abcd'), isFalse);
  });

  test('picks the home network address', () {
    expect(
      pickLanAddress(['100.64.1.2', '10.0.0.5', '192.168.1.20']),
      '192.168.1.20',
    );
    expect(pickLanAddress(['172.20.0.3']), '172.20.0.3');
    expect(pickLanAddress(['172.40.0.3', '8.8.8.8']), isNull);
  });

  test('ROM folders: one per system, art and saves skipped', () async {
    final root = await Directory.systemTemp.createTemp('roms');
    addTearDown(() => root.delete(recursive: true));
    for (final f in [
      'snes/a.sfc',
      'snes/b.zip',
      'snes/a.srm',
      'psx/ff/ff.chd',
      'snes/media/a.png',
      'gba/.hidden',
    ]) {
      final file = File('${root.path}/$f');
      await file.parent.create(recursive: true);
      await file.writeAsString('x');
    }
    final r = await scanRomFolders([root.path]);
    expect({for (final x in r) x.system: x.count}, {'psx': 1, 'snes': 2});
    expect(looksLikeRom('game.iso'), isTrue);
    expect(looksLikeRom('cover.png'), isFalse);
  });

  test('server: hello is open, report needs the token', () async {
    var token = 'secret-token';
    final server = CompanionServer(
      token: () => token,
      name: () => 'Deck',
      kind: 'steamos',
      report: () async => DeviceReport(
        at: DateTime.utc(2026),
        deviceId: 'id',
        name: 'Deck',
        kind: 'steamos',
      ),
    );
    final port = await server.start(preferredPort: 0, loopbackOnly: true);
    addTearDown(server.stop);
    final client = HttpClient();
    addTearDown(client.close);
    Future<(int, String)> get(String path, [String? bearer]) async {
      final req = await client.get('127.0.0.1', port, path);
      if (bearer != null) req.headers.set('Authorization', 'Bearer $bearer');
      final res = await req.close();
      return (res.statusCode, await utf8.decodeStream(res));
    }

    final hello = await get('/v1/hello');
    expect(hello.$1, 200);
    expect(jsonDecode(hello.$2)['kind'], 'steamos');
    expect((await get('/v1/report')).$1, 401);
    expect((await get('/v1/report', 'wrong')).$1, 401);
    final ok = await get('/v1/report', 'secret-token');
    expect(ok.$1, 200);
    expect(jsonDecode(ok.$2)['name'], 'Deck');
    // Forgetting phones: the old token stops working.
    token = 'new-token';
    expect((await get('/v1/report', 'secret-token')).$1, 401);
    expect((await get('/nope')).$1, 404);
  });
}
