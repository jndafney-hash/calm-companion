/// The companion's own settings, one JSON file in app support.
library;

import 'dart:convert';
import 'dart:io';

import 'pairing.dart';
import 'trust.dart';

class CompanionSettings {
  CompanionSettings({
    required this.deviceId,
    required this.token,
    required this.name,
    List<String>? romFolders,
    List<String>? appFolders,
    List<TrustedNetwork>? trusted,
    this.startWithWindows = true,
    this.autoUpdate = true,
    this.lastUpdateCheck,
    this.runInBackground = true,
  }) : romFolders = romFolders ?? [],
       appFolders = appFolders ?? [],
       trusted = trusted ?? [];

  String deviceId;
  String token;
  String name;
  List<String> romFolders;

  /// Build 12: extra folders to look in for emulators (Windows).
  List<String> appFolders;

  /// Phone hotspots let through the firewall (build 3).
  List<TrustedNetwork> trusted;

  /// Build 14: start at sign-in in the background (Windows).
  bool startWithWindows;

  /// Build 14: check once a day and install by itself when not playing.
  bool autoUpdate;
  DateTime? lastUpdateCheck;

  /// Build 15: keep running in the background with a quiet notification
  /// (Android).
  bool runInBackground;

  Map<String, Object?> toJson() => {
    'deviceId': deviceId,
    'token': token,
    'name': name,
    'romFolders': romFolders,
    'appFolders': appFolders,
    'trusted': [for (final t in trusted) t.toJson()],
    'startWithWindows': startWithWindows,
    'autoUpdate': autoUpdate,
    'runInBackground': runInBackground,
    if (lastUpdateCheck != null)
      'lastUpdateCheck': lastUpdateCheck!.toUtc().toIso8601String(),
  };

  static Future<CompanionSettings> load(
    File file, {
    required String defaultName,
  }) async {
    try {
      final j = (jsonDecode(await file.readAsString()) as Map)
          .cast<String, Object?>();
      final id = j['deviceId'], token = j['token'];
      if (id is String &&
          id.isNotEmpty &&
          token is String &&
          token.isNotEmpty) {
        return CompanionSettings(
          deviceId: id,
          token: token,
          name: j['name'] is String && (j['name'] as String).isNotEmpty
              ? j['name'] as String
              : defaultName,
          romFolders: [
            for (final f in (j['romFolders'] as List?) ?? const [])
              if (f is String) f,
          ],
          appFolders: [
            for (final f in (j['appFolders'] as List?) ?? const [])
              if (f is String) f,
          ],
          trusted: [
            for (final t in (j['trusted'] as List?) ?? const [])
              ?TrustedNetwork.fromJson(t),
          ],
          startWithWindows: j['startWithWindows'] != false,
          autoUpdate: j['autoUpdate'] != false,
          runInBackground: j['runInBackground'] != false,
          lastUpdateCheck: j['lastUpdateCheck'] is String
              ? DateTime.tryParse(j['lastUpdateCheck'] as String)
              : null,
        );
      }
    } catch (_) {}
    final s = CompanionSettings(
      deviceId: newToken().substring(0, 16),
      token: newToken(),
      name: defaultName,
    );
    await s.save(file);
    return s;
  }

  Future<void> save(File file) async {
    try {
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonEncode(toJson()));
      await tmp.rename(file.path);
    } catch (_) {}
  }
}
