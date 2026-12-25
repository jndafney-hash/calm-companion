import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'dart:async';

import 'collect/autostart.dart';
import 'collect/collector.dart';
import 'collect/updater.dart';
import 'core/auto_update.dart';
import 'core/pairing.dart';
import 'core/report.dart';
import 'core/settings.dart';
import 'core/trust.dart';
import 'server/server.dart';
import 'server/trust_windows.dart';

String get deviceKind => Platform.isWindows
    ? 'windows'
    : Platform.isAndroid
    ? 'android'
    : 'linux';

/// Everything the screen shows, and the server behind it.
class CompanionState extends ChangeNotifier {
  CompanionState(this.settings, this.file, {this.appBuild = 0});
  final CompanionSettings settings;
  final File file;

  /// This build (0 = a local build: never updates itself).
  final int appBuild;

  /// Build 14: an update that's downloaded, waiting for you to stop
  /// playing.
  File? _pending;
  int? pendingBuild;
  Timer? _autoTimer;
  late final CompanionServer server;
  String? address;
  DateTime? lastAsked;
  bool refreshing = false;
  DeviceReport? lastReport;

  /// The network [address] is on (Windows), for "Trust this network".
  NetworkInfo? network;
  bool trusting = false;

  TrustedNetwork? get trustedHere {
    final n = network;
    if (n == null) return null;
    for (final t in settings.trusted) {
      if (t.name == n.name && t.gateway == n.gateway) return t;
    }
    return null;
  }

  /// A Public network that isn't trusted yet: phones can't get in.
  bool get blockedHere =>
      network != null && network!.isPublic && trustedHere == null;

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
    // Build 14: keep cc starting at sign-in from wherever it is now, and
    // check for updates a little after start, then hourly (a check only
    // goes online once a day).
    if (Platform.isWindows) {
      unawaited(Background.startWithWindows(settings.startWithWindows));
    }
    _autoTimer = Timer(const Duration(minutes: 2), () {
      autoUpdate();
      _autoTimer = Timer.periodic(
        const Duration(hours: 1),
        (_) => autoUpdate(),
      );
    });
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    super.dispose();
  }

  /// Systems where cc can replace itself without you (Android: build 15).
  bool get canSelfUpdate =>
      Platform.isWindows ||
      (Platform.isLinux && Platform.environment['APPIMAGE'] != null);

  /// Once a day: look for a newer cc, download it, and install it when no
  /// game is running. cc restarts in the background by itself.
  Future<void> autoUpdate() async {
    if (!settings.autoUpdate || appBuild == 0 || !canSelfUpdate) return;
    var f = _pending;
    if (f == null) {
      final now = DateTime.now();
      if (!shouldCheck(settings.lastUpdateCheck, now)) return;
      final u = await Updater.check();
      settings.lastUpdateCheck = now;
      await settings.save(file);
      notifyListeners();
      if (u == null || u.build <= appBuild) return;
      f = await Updater.download(u, (_) {});
      if (f == null) return;
      _pending = f;
      pendingBuild = u.build;
      notifyListeners();
    }
    if (await Background.playing()) return; // try again in an hour
    await Updater.install(f, background: true);
  }

  Future<void> setStartWithWindows(bool on) async {
    settings.startWithWindows = on;
    await settings.save(file);
    notifyListeners();
    await Background.startWithWindows(on);
  }

  Future<void> setAutoUpdate(bool on) async {
    settings.autoUpdate = on;
    await settings.save(file);
    notifyListeners();
    if (on) unawaited(autoUpdate());
  }

  Future<DeviceReport> _collect() async {
    final r = await collectReport(
      CollectSettings(
        deviceId: settings.deviceId,
        name: settings.name,
        romFolders: settings.romFolders,
        appFolders: settings.appFolders,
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
    network = address == null ? null : await networkFor(address!);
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

  /// Build 12: one more place to look for emulators.
  Future<void> addAppFolder(String path) async {
    final p = path.trim();
    if (p.isEmpty || settings.appFolders.contains(p)) return;
    settings.appFolders = [...settings.appFolders, p];
    await settings.save(file);
    await refresh();
  }

  Future<void> removeAppFolder(String path) async {
    settings.appFolders = [
      for (final f in settings.appFolders)
        if (f != path) f,
    ];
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

  /// Lets the phone whose hotspot this is (its gateway) through the
  /// firewall, on our port only. Windows asks first.
  Future<bool> trustNetwork() async {
    final n = network, port = server.port;
    if (n == null || port == null || !isPrivateIPv4(n.gateway)) return false;
    final t = TrustedNetwork(n.name, n.gateway);
    trusting = true;
    notifyListeners();
    final ok = await runElevatedNetsh(
      addRuleArgs(t, port, Platform.resolvedExecutable),
    );
    if (ok) {
      settings.trusted = [
        for (final x in settings.trusted)
          if (x.ruleName != t.ruleName) x,
        t,
      ];
      await settings.save(file);
    }
    trusting = false;
    notifyListeners();
    return ok;
  }

  Future<void> untrust(TrustedNetwork t) async {
    trusting = true;
    notifyListeners();
    final ok = await runElevatedNetsh(deleteRuleArgs(t));
    if (ok) {
      settings.trusted = [
        for (final x in settings.trusted)
          if (x.ruleName != t.ruleName) x,
      ];
      await settings.save(file);
    }
    trusting = false;
    notifyListeners();
  }

  /// New token: every paired phone has to scan again.
  Future<void> forgetPhones() async {
    settings.token = newToken();
    await settings.save(file);
    notifyListeners();
  }
}
