import 'dart:io';

import 'package:calm_companion/collect/sqlite_read.dart';
import 'package:calm_companion/core/report.dart';
import 'package:calm_companion/core/stores.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('GOG Galaxy library through the system SQLite, read-only', () {
    final rows = readSqlite(
      '${Directory.current.path}/test/fixtures/galaxy-2.0.db',
      galaxyQuery,
    );
    // CI machines without libsqlite3 skip the file part.
    if (rows == null) return;
    final games = parseGalaxyRows(rows);
    expect(games.map((g) => '${g.source}:${g.title}'), [
      'playstation:Bloodborne',
      'epic:Fortnite',
      'gog:Unreal Gold (Classic)',
    ]);
    expect(games.every((g) => !g.installed), isTrue);
    expect(games.last.id, '1207658924');
    expect(readSqlite('/nope/missing.db', galaxyQuery), isNull);
  });

  test('Epic catcache: base games only, once each', () {
    final text = File('test/fixtures/catcache.bin').readAsStringSync();
    final g = parseEpicCatcache(text);
    expect(g.map((x) => x.title), ['Hades']);
    expect(g.single.id, 'ns1:a');
    expect(parseEpicCatcache('not base64!'), isEmpty);
  });

  test('Heroic libraries and merging with installed Steam games', () {
    final gog = parseHeroic(
      '{"games":[{"app_name":"1","title":"Gwent","is_installed":true},'
          '{"app_name":"2","title":"Witcher 3"}]}',
      'gog',
    );
    expect(gog.length, 2);
    expect(gog.first.installed, isTrue);
    expect(
      parseHeroic(
        '{"library":[{"app_name":"x","title":"Celeste"}]}',
        'epic',
      ).single.source,
      'epic',
    );
    final merged = mergeGames([
      const GameInfo(
        source: 'gog',
        id: '2',
        title: 'Witcher 3',
        installed: false,
      ),
      const GameInfo(source: 'gog', id: '2', title: 'Witcher 3'),
      const GameInfo(source: 'steam', id: '10', title: 'CS'),
    ]);
    expect(merged.length, 2);
    expect(merged.firstWhere((g) => g.id == '2').installed, isTrue);
  });
}
