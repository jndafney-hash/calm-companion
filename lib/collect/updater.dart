import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../core/update.dart';

/// Build 9: check, download, verify and install cc's own update.
class Updater {
  static String get os => Platform.isWindows
      ? 'windows'
      : Platform.isAndroid
      ? 'android'
      : Platform.isLinux
      ? 'linux'
      : '';

  /// Null: couldn't check (offline) or nothing for this system.
  static Future<UpdateInfo?> check() async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await c.getUrl(Uri.parse(versionUrl));
      req.headers.set(HttpHeaders.userAgentHeader, 'CalmCompanion');
      final res = await req.close().timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return null;
      final body = await res.transform(utf8.decoder).join();
      return parseVersion(jsonDecode(body), os);
    } on Object {
      return null;
    } finally {
      c.close();
    }
  }

  /// Downloads [u] to a temp file and checks its SHA-256. [progress]
  /// gets 0..1. Null if the download failed or didn't match.
  static Future<File?> download(
    UpdateInfo u,
    void Function(double) progress,
  ) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await c.getUrl(Uri.parse(u.url));
      req.headers.set(HttpHeaders.userAgentHeader, 'CalmCompanion');
      final res = await req.close();
      if (res.statusCode != 200) return null;
      final total = res.contentLength;
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in res) {
        bytes.add(chunk);
        if (total > 0) progress(bytes.length / total);
      }
      final data = bytes.takeBytes();
      if (sha256Hex(data) != u.sha256) return null;
      final name = switch (os) {
        'windows' => 'CalmCompanion-update.zip',
        'android' => 'CalmCompanion.apk',
        _ => 'CalmCompanion.AppImage',
      };
      // Build 13: on Android the installer only takes files from the
      // app's own cache folder, so save the update there.
      final dir = Directory(
        Platform.isAndroid
            ? (await _channel.invokeMethod<String>('updateDir'))!
            : '${Directory.systemTemp.path}${Platform.pathSeparator}cc_update',
      )..createSync(recursive: true);
      final f = File('${dir.path}${Platform.pathSeparator}$name');
      await f.writeAsBytes(data, flush: true);
      return f;
    } on Object {
      return null;
    } finally {
      c.close();
    }
  }

  static const _channel = MethodChannel('cc/storage');

  /// Android said cc must be allowed to install apps first (its settings
  /// page is open); [install] again once the person comes back.
  static const needsAllow = 'allow';

  /// Installs [f] and restarts cc. Returns a message when it can't
  /// ([needsAllow] when Android must allow installs from cc first).
  /// [background]: start the new cc quietly (an automatic update).
  static Future<String?> install(File f, {bool background = false}) async {
    if (Platform.isWindows) {
      // PowerShell single-quoted strings: a ' is written twice.
      String q(String v) => v.replaceAll("'", "''");
      final exe = q(Platform.resolvedExecutable);
      final dir = q(File(Platform.resolvedExecutable).parent.path);
      final zip = q(f.path);
      final script = File('${f.parent.path}\\cc_update.ps1');
      await script.writeAsString('''
\$ErrorActionPreference = 'Stop'
Wait-Process -Id $pid -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 500
\$tmp = Join-Path \$env:TEMP 'cc_update_files'
if (Test-Path \$tmp) { Remove-Item \$tmp -Recurse -Force }
Expand-Archive -LiteralPath '$zip' -DestinationPath \$tmp -Force
Copy-Item -Path (Join-Path \$tmp '*') -Destination '$dir' -Recurse -Force
Start-Process -FilePath '$exe'${background ? " -ArgumentList '--background'" : ''}
''');
      await Process.start('powershell', [
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-WindowStyle',
        'Hidden',
        '-File',
        script.path,
      ], mode: ProcessStartMode.detached);
      exit(0);
    }
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod<void>('installApk', {'path': f.path});
        return null;
      } on PlatformException catch (e) {
        if (e.code == 'allow') return needsAllow;
        return e.message ?? 'The installer didn\'t open';
      }
    }
    if (Platform.isLinux) {
      final image = Platform.environment['APPIMAGE'];
      if (image == null) {
        return 'Only the AppImage updates itself. Download the new build '
            'from the Calm Companion releases page.';
      }
      await Process.run('chmod', ['+x', f.path]);
      await f.copy('$image.new');
      await Process.run('chmod', ['+x', '$image.new']);
      await File('$image.new').rename(image);
      await Process.start(image, [
        if (background) '--background',
      ], mode: ProcessStartMode.detached);
      exit(0);
    }
    return 'Updates aren\'t supported here';
  }
}
