import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'collect/collector.dart';
import 'core/pairing.dart';
import 'core/report.dart';
import 'core/settings.dart';
import 'server/server.dart';

String get deviceKind => Platform.isWindows
    ? 'windows'
    : Platform.isAndroid
    ? 'android'
    : 'linux';

/// Everything the screen shows, and the server behind it.
class CompanionState extends ChangeNotifier {
  CompanionState(this.settings, this.file);
  final CompanionSettings settings;
  final File file;
  late final CompanionServer server;
  String? address;
  DateTime? lastAsked;
  bool refreshing = false;
  DeviceReport? lastReport;

  Pairing? get pairing => address == null || server.port == null
      ? null
      : Pairing(
          host: address!,
          port: server.port!,
          token: settings.token,
          name: settings.name,
        );

  Future<void> start() async {
    server = CompanionServer(
      token: () => settings.token,
      name: () => settings.name,
      kind: deviceKind,
      report: _collect,
      onRequest: (_) {
        lastAsked = DateTime.now();
        notifyListeners();
      },
    );
    await server.start();
    address = await localAddress();
    refresh();
  }

  Future<DeviceReport> _collect() async {
    final r = await collectReport(
      CollectSettings(
        deviceId: settings.deviceId,
        name: settings.name,
        romFolders: settings.romFolders,
      ),
    );
    lastReport = r;
    notifyListeners();
    return r;
  }

  Future<void> refresh() async {
    refreshing = true;
    notifyListeners();
    address = await localAddress();
    await _collect();
    refreshing = false;
    notifyListeners();
  }

  Future<void> rename(String name) async {
    if (name.trim().isEmpty) return;
    settings.name = name.trim();
    await settings.save(file);
    notifyListeners();
  }

  Future<void> addRomFolder(String path) async {
    final p = path.trim();
    if (p.isEmpty || settings.romFolders.contains(p)) return;
    settings.romFolders = [...settings.romFolders, p];
    await settings.save(file);
    await refresh();
  }

  Future<void> removeRomFolder(String path) async {
    settings.romFolders = [
      for (final f in settings.romFolders)
        if (f != path) f,
    ];
    await settings.save(file);
    await refresh();
  }

  /// New token: every paired phone has to scan again.
  Future<void> forgetPhones() async {
    settings.token = newToken();
    await settings.save(file);
    notifyListeners();
  }
}
