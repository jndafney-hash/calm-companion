import 'dart:io';

import '../core/auto_update.dart';

/// Build 14: start cc at sign-in, quietly (`--background`: tray icon
/// only), and tell whether a game is running right now.
class Background {
  static const _run = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';

  /// Adds or removes cc from the programs Windows starts at sign-in
  /// (this user only). Kept pointing at wherever cc is now.
  static Future<void> startWithWindows(bool on) async {
    if (!Platform.isWindows) return;
    try {
      if (on) {
        await Process.run('reg', [
          'add',
          _run,
          '/v',
          'CalmCompanion',
          '/t',
          'REG_SZ',
          '/d',
          '"${Platform.resolvedExecutable}" --background',
          '/f',
        ]);
      } else {
        await Process.run('reg', ['delete', _run, '/v', 'CalmCompanion', '/f']);
      }
    } on Object {
      // Left as it was.
    }
  }

  /// True while Steam says a game is running (updates wait for that).
  static Future<bool> playing() async {
    try {
      if (Platform.isWindows) {
        final r = await Process.run('reg', [
          'query',
          r'HKCU\Software\Valve\Steam',
          '/v',
          'RunningAppID',
        ]);
        return playingFrom('${r.stdout}');
      }
      if (Platform.isLinux) {
        final home = Platform.environment['HOME'] ?? '';
        final f = File('$home/.steam/registry.vdf');
        if (await f.exists()) return playingFrom(await f.readAsString());
      }
    } on Object {
      // Unknown: not playing.
    }
    return false;
  }
}
