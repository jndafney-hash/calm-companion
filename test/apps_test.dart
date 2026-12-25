import 'package:calm_companion/collect/apps.dart';
import 'package:calm_companion/core/report.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('gaming app names', () {
    expect(isGamingAppName('RetroArch'), isTrue);
    expect(isGamingAppName('duckstation-qt-x64-ReleaseLTCG'), isTrue);
    expect(isGamingAppName('Steam'), isTrue);
    expect(isGamingAppName('Eden'), isTrue);
    expect(isGamingAppName('Garden Planner'), isFalse);
    expect(isGamingAppName('Shares Tracker'), isFalse);
    expect(isGamingAppName('unins000 RetroArch'), isFalse);
    expect(isGamingAppName('Xbox Identity Provider'), isFalse);
    expect(isGamingAppName('Microsoft Edge'), isFalse);
  });

  test('tidy exe names', () {
    expect(tidyAppName('duckstation-qt-x64-ReleaseLTCG'), 'duckstation');
    expect(tidyAppName('retroarch'), 'retroarch');
    expect(tidyAppName('pcsx2-qt'), 'pcsx2');
  });

  test('apps from all places are merged once, with icons', () {
    final found = parseWinApps([
      {'name': 'Microsoft Edge', 'version': '120', 'source': 'installed'},
      {
        'name': 'PCSX2',
        'version': '2.2',
        'source': 'installed',
        'exe': r'C:\PCSX2\pcsx2-qt.exe',
      },
      {'name': 'PCSX2', 'source': 'start', 'exe': r'C:\PCSX2\pcsx2-qt.exe'},
      {
        'name': 'duckstation-qt-x64-ReleaseLTCG',
        'version': '0.1',
        'source': 'folder',
        'exe': r'C:\emu\duck.exe',
      },
      {'name': 'Xbox', 'source': 'store', 'png': r'C:\x\logo.png'},
    ]);
    expect(found, hasLength(5));
    final paths = iconPaths(found);
    expect(paths, [
      r'C:\PCSX2\pcsx2-qt.exe',
      r'C:\emu\duck.exe',
      r'C:\x\logo.png',
    ]);
    final apps = mergeApps(found, {
      r'C:\PCSX2\pcsx2-qt.exe': 'AAA',
      r'C:\x\logo.png': 'BBB',
    });
    expect(apps.map((a) => a.name), [
      'Microsoft Edge',
      'PCSX2',
      'duckstation',
      'Xbox',
    ]);
    final pcsx2 = apps[1];
    expect(pcsx2.version, '2.2');
    expect(pcsx2.icon, 'AAA');
    expect(pcsx2.source, 'installed');
    expect(apps[0].icon, isNull);
    expect(apps[0].source, isNull);
    expect(apps[2].source, 'folder');
    expect(apps[3].icon, 'BBB');
    // One object (not a list) is read too.
    expect(parseWinApps({'name': 'Steam'}), hasLength(1));
  });

  test('scripts carry the folders and paths safely', () {
    final s = winAppsScript([r"D:\Kid's Emulators"]);
    expect(s, contains(r"Kid''s Emulators"));
    expect(s, contains('Get-AppxPackage'));
    expect(winIconsScript([r'C:\a.exe']), contains('ExtractAssociatedIcon'));
  });

  test('app info keeps source, path and icon', () {
    final a = AppInfo.fromJson(
      const AppInfo(
        'RetroArch',
        '1.20',
        source: 'steam',
        path: r'D:\S',
        icon: 'X',
      ).toJson(),
    );
    expect(a.source, 'steam');
    expect(a.path, r'D:\S');
    expect(a.icon, 'X');
    final g = GameInfo.fromJson(
      const GameInfo(
        source: 'steam',
        id: '1',
        title: 'T',
        path: r'D:\SteamLibrary',
      ).toJson(),
    );
    expect(g.path, r'D:\SteamLibrary');
  });
}
