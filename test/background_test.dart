import 'dart:io';

import 'package:calm_companion/core/auto_update.dart';
import 'package:calm_companion/core/settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('checks for updates about once a day', () {
    final now = DateTime(2026, 12, 25, 9);
    expect(shouldCheck(null, now), isTrue);
    expect(shouldCheck(now.subtract(const Duration(hours: 3)), now), isFalse);
    expect(shouldCheck(now.subtract(const Duration(hours: 21)), now), isTrue);
  });

  test('knows when a Steam game is running', () {
    const idle =
        '\r\nHKEY_CURRENT_USER\\Software\\Valve\\Steam\r\n'
        '    RunningAppID    REG_DWORD    0x0\r\n';
    const playing =
        'HKEY_CURRENT_USER\\Software\\Valve\\Steam\n'
        '    RunningAppID    REG_DWORD    0x6c0c6\n';
    expect(runningAppId(idle), 0);
    expect(runningAppId(playing), 0x6c0c6);
    expect(playingFrom(idle), isFalse);
    expect(playingFrom(playing), isTrue);
    expect(playingFrom('"RunningAppID"\t\t"1145360"'), isTrue);
    expect(playingFrom('"RunningAppID"\t\t"0"'), isFalse);
    expect(playingFrom('ERROR: not found'), isFalse);
  });

  test('background settings default on and are kept', () async {
    final dir = await Directory.systemTemp.createTemp('cc_bg');
    final f = File('${dir.path}/companion.json');
    final s = await CompanionSettings.load(f, defaultName: 'Go');
    expect(s.startWithWindows, isTrue);
    expect(s.autoUpdate, isTrue);
    s
      ..autoUpdate = false
      ..lastUpdateCheck = DateTime.utc(2026, 12, 25, 6);
    await s.save(f);
    final again = await CompanionSettings.load(f, defaultName: 'Go');
    expect(again.autoUpdate, isFalse);
    expect(again.startWithWindows, isTrue);
    expect(again.lastUpdateCheck, DateTime.utc(2026, 12, 25, 6));
    await dir.delete(recursive: true);
  });
}
