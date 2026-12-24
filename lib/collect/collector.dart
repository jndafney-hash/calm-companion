/// Reads this device's details. dart:io only, read-only, never throws:
/// anything it can't read is left out of the report.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import '../core/report.dart';
import '../core/stores.dart';
import 'sqlite_read.dart';
import '../core/vdf.dart';
import 'linux_info.dart';
import 'roms.dart';

/// What the user set in the app (name, ROM folders).
class CollectSettings {
  const CollectSettings({
    required this.deviceId,
    required this.name,
    this.romFolders = const [],
  });
  final String deviceId;
  final String name;
  final List<String> romFolders;
}

Future<DeviceReport> collectReport(
  CollectSettings s, {
  DateTime Function() now = DateTime.now,
}) async {
  final base = Platform.isWindows
      ? await _windows()
      : Platform.isAndroid
      ? await _android()
      : await _linux();
  final games = mergeGames([...await steamGames(), ...await ownedGames()]);
  final roms = await scanRomFolders(s.romFolders);
  return DeviceReport(
    at: now(),
    deviceId: s.deviceId,
    name: s.name,
    kind: base.kind,
    os: base.os,
    osVersion: base.osVersion,
    maker: base.maker,
    model: base.model,
    cpu: base.cpu,
    ramMb: base.ramMb,
    storage: base.storage,
    battery: base.battery,
    health: base.health,
    apps: base.apps,
    games: games,
    roms: roms,
  );
}

class _Base {
  _Base(this.kind);
  final String kind;
  String? os, osVersion, maker, model, cpu;
  int? ramMb;
  List<StorageInfo> storage = const [];
  BatteryInfo? battery;
  HealthInfo? health;
  List<AppInfo> apps = const [];
}

Future<String?> _read(String path) async {
  try {
    return (await File(path).readAsString()).trim();
  } catch (_) {
    return null;
  }
}

Future<String?> _run(
  String exe,
  List<String> args, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  try {
    final r = await Process.run(
      exe,
      args,
      stdoutEncoding: utf8,
    ).timeout(timeout);
    return r.exitCode == 0 ? (r.stdout as String).trim() : null;
  } catch (_) {
    return null;
  }
}

Future<_Base> _linux() async {
  final osr = parseOsRelease(await _read('/etc/os-release') ?? '');
  final steamOs = (osr['ID'] ?? '') == 'steamos';
  final b = _Base(steamOs ? 'steamos' : 'linux');
  b.os = osr['PRETTY_NAME'] ?? osr['NAME'];
  b.osVersion = osr['VERSION_ID'] ?? osr['BUILD_ID'];
  b.maker = await _read('/sys/devices/virtual/dmi/id/sys_vendor');
  b.model = await _read('/sys/devices/virtual/dmi/id/product_name');
  b.cpu = cpuModel(await _read('/proc/cpuinfo') ?? '');
  b.ramMb = memTotalMb(await _read('/proc/meminfo') ?? '');
  b.storage = parseDf(await _run('df', ['-kP']) ?? '');
  b.battery = await _linuxBattery();
  b.health = await _linuxHealth();
  b.apps = await _linuxApps();
  return b;
}

Future<BatteryInfo?> _linuxBattery() async {
  try {
    final dir = Directory('/sys/class/power_supply');
    if (!await dir.exists()) return null;
    await for (final e in dir.list()) {
      final type = await _read('${e.path}/type');
      if (type != 'Battery') continue;
      final cap = int.tryParse(await _read('${e.path}/capacity') ?? '');
      final status = await _read('${e.path}/status');
      final full =
          int.tryParse(await _read('${e.path}/energy_full') ?? '') ??
          int.tryParse(await _read('${e.path}/charge_full') ?? '');
      final design =
          int.tryParse(await _read('${e.path}/energy_full_design') ?? '') ??
          int.tryParse(await _read('${e.path}/charge_full_design') ?? '');
      return BatteryInfo(
        percent: cap,
        charging: status == null
            ? null
            : status == 'Charging' || status == 'Full',
        healthPercent: full != null && design != null && design > 0
            ? (full * 100 / design).round().clamp(0, 100)
            : null,
      );
    }
  } catch (_) {}
  return null;
}

/// Temperatures from hwmon (CPU: k10temp/coretemp/acpitz; GPU: amdgpu),
/// free memory, uptime, battery cycles.
Future<HealthInfo> _linuxHealth() async {
  int? cpu, gpu, cycles;
  try {
    final dir = Directory('/sys/class/hwmon');
    if (await dir.exists()) {
      await for (final e in dir.list()) {
        final name = await _read('${e.path}/name') ?? '';
        final t = int.tryParse(await _read('${e.path}/temp1_input') ?? '');
        if (t == null) continue;
        final c = (t / 1000).round();
        if (name == 'amdgpu' || name == 'nouveau') {
          gpu ??= c;
        } else if (const [
          'k10temp',
          'coretemp',
          'zenpower',
          'acpitz',
        ].contains(name)) {
          cpu ??= c;
        }
      }
    }
    final ps = Directory('/sys/class/power_supply');
    if (await ps.exists()) {
      await for (final e in ps.list()) {
        if (await _read('${e.path}/type') != 'Battery') continue;
        cycles = int.tryParse(await _read('${e.path}/cycle_count') ?? '');
        break;
      }
    }
  } catch (_) {}
  final mem = await _read('/proc/meminfo') ?? '';
  return HealthInfo(
    cpuTempC: cpu,
    gpuTempC: gpu,
    ramFreeMb: memAvailableMb(mem),
    uptimeMin: uptimeMinutes(await _read('/proc/uptime') ?? ''),
    batteryCycles: cycles == 0 ? null : cycles,
  );
}

/// Flatpaks (how SteamOS installs apps) plus a few known AppImages.
Future<List<AppInfo>> _linuxApps() async {
  final out = <AppInfo>[];
  final fp = await _run('flatpak', ['list', '--app', '--columns=name,version']);
  if (fp != null) {
    for (final line in const LineSplitter().convert(fp)) {
      final parts = line.split('\t');
      if (parts.first.trim().isEmpty) continue;
      out.add(
        AppInfo(
          parts.first.trim(),
          parts.length > 1 && parts[1].trim().isNotEmpty
              ? parts[1].trim()
              : null,
        ),
      );
    }
  }
  final home = Platform.environment['HOME'];
  if (home != null) {
    // EmuDeck keeps its version here.
    final emu =
        await _read('$home/.config/EmuDeck/backend/version.md') ??
        await _read('$home/emudeck/version.md');
    if (emu != null && emu.isNotEmpty) {
      out.add(AppInfo('EmuDeck', emu.split('\n').first));
    }
  }
  return out;
}

Future<_Base> _android() async {
  final b = _Base('android');
  Future<String?> prop(String k) async {
    final v = await _run('getprop', [k]);
    return v == null || v.isEmpty ? null : v;
  }

  b.os = 'Android ${await prop('ro.build.version.release') ?? ''}'.trim();
  b.osVersion = await prop('ro.build.display.id');
  b.maker = await prop('ro.product.manufacturer');
  b.model = await prop('ro.product.model');
  b.cpu =
      await prop('ro.soc.model') ??
      await prop('ro.board.platform') ??
      cpuModel(await _read('/proc/cpuinfo') ?? '');
  b.ramMb = memTotalMb(await _read('/proc/meminfo') ?? '');
  b.storage = parseDf(await _run('df', ['-k']) ?? '')
      .where((s) => s.mount == '/data' || s.mount.startsWith('/storage'))
      .toList();
  final level = int.tryParse(
    await _read('/sys/class/power_supply/battery/capacity') ?? '',
  );
  final status = await _read('/sys/class/power_supply/battery/status');
  final bt = int.tryParse(
    await _read('/sys/class/power_supply/battery/temp') ?? '',
  );
  b.health = HealthInfo(
    batteryTempC: bt == null ? null : (bt / 10).round(),
    ramFreeMb: memAvailableMb(await _read('/proc/meminfo') ?? ''),
    uptimeMin: uptimeMinutes(await _read('/proc/uptime') ?? ''),
    batteryCycles: int.tryParse(
      await _read('/sys/class/power_supply/battery/cycle_count') ?? '',
    ),
  );
  if (level != null) {
    b.battery = BatteryInfo(
      percent: level,
      charging: status == null
          ? null
          : status == 'Charging' || status == 'Full',
    );
  }
  return b;
}

/// The `health` part of the Windows script's JSON. Pure, tested.
HealthInfo parseWinHealth(Map<String, Object?> h) {
  int? n(Object? v) => v is num ? v.round() : null;
  final disks = h['disks'];
  return HealthInfo(
    cpuTempC: n(h['cpuTemp']),
    cpuLoadPercent: n(h['load']),
    ramFreeMb: n(h['ramFreeMb']),
    uptimeMin: n(h['uptimeMin']),
    batteryCycles: n(h['cycles']) == 0 ? null : n(h['cycles']),
    disks: [
      for (final d in disks is List ? disks : [disks])
        if (d is Map && d['name'] is String)
          DiskHealth(
            (d['name'] as String).trim(),
            status: d['status'] is String && (d['status'] as String).isNotEmpty
                ? d['status'] as String
                : null,
            wearPercent: n(d['wear']),
            tempC: n(d['temp']) == 0 ? null : n(d['temp']),
          ),
    ],
  );
}

/// One PowerShell call returning JSON: OS, model, CPU, RAM, disks, battery.
const _winScript = r'''
$ErrorActionPreference='SilentlyContinue'
$os=Get-CimInstance Win32_OperatingSystem
$cs=Get-CimInstance Win32_ComputerSystem
$cpu=(Get-CimInstance Win32_Processor | Select-Object -First 1).Name
$disks=@(Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" | ForEach-Object { @{mount=$_.DeviceID; totalMb=[int64]($_.Size/1MB); freeMb=[int64]($_.FreeSpace/1MB)} })
$bat=Get-CimInstance Win32_Battery | Select-Object -First 1
$full=(Get-CimInstance -Namespace root\wmi -ClassName BatteryFullChargedCapacity | Select-Object -First 1).FullChargedCapacity
$design=(Get-CimInstance -Namespace root\wmi -ClassName BatteryStaticData | Select-Object -First 1).DesignedCapacity
$cyc=(Get-CimInstance -Namespace root\wmi -ClassName BatteryCycleCount | Select-Object -First 1).CycleCount
$tz=@(Get-CimInstance Win32_PerfFormattedData_Counters_ThermalZoneInformation | ForEach-Object { [double]$_.HighPrecisionTemperature/10 - 273.15 } | Where-Object { $_ -gt 0 -and $_ -lt 130 })
$load=(Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average
$pd=@(Get-PhysicalDisk | ForEach-Object { $r=$_ | Get-StorageReliabilityCounter; @{name=$_.FriendlyName; status="$($_.HealthStatus)"; wear=$r.Wear; temp=$r.Temperature} })
$up=[int]((Get-Date)-$os.LastBootUpTime).TotalMinutes
$health=@{cpuTemp=if($tz.Count){($tz | Measure-Object -Maximum).Maximum}else{$null}; load=$load; ramFreeMb=[int64]($os.FreePhysicalMemory/1KB); uptimeMin=$up; cycles=$cyc; disks=$pd}
$apps=@(Get-ItemProperty 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*','HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*' | Where-Object { $_.DisplayName -and -not $_.SystemComponent } | ForEach-Object { @{name=$_.DisplayName; version=$_.DisplayVersion} })
@{os=$os.Caption; osVersion=$os.Version; maker=$cs.Manufacturer; model=$cs.Model; cpu=$cpu; ramMb=[int64]($cs.TotalPhysicalMemory/1MB); storage=$disks; battery=if($bat){@{percent=[int]$bat.EstimatedChargeRemaining; charging=($bat.BatteryStatus -eq 2); full=$full; design=$design}}else{$null}; health=$health; apps=$apps} | ConvertTo-Json -Depth 5 -Compress
''';

Future<_Base> _windows() async {
  final b = _Base('windows');
  // Build 6: sent encoded (a many-line -Command could be cut at the first
  // line break) and given longer: the first run after boot is slow.
  final units = <int>[];
  for (final c in _winScript.codeUnits) {
    units
      ..add(c & 0xFF)
      ..add(c >> 8);
  }
  final out = await _run('powershell', [
    '-NoProfile',
    '-NonInteractive',
    '-ExecutionPolicy',
    'Bypass',
    '-EncodedCommand',
    base64Encode(units),
  ], timeout: const Duration(seconds: 60));
  if (out == null) return b;
  try {
    final j = (jsonDecode(out) as Map).cast<String, Object?>();
    b.os = j['os'] as String?;
    b.osVersion = j['osVersion'] as String?;
    b.maker = j['maker'] as String?;
    b.model = j['model'] as String?;
    b.cpu = (j['cpu'] as String?)?.trim();
    b.ramMb = (j['ramMb'] as num?)?.round();
    final st = j['storage'];
    b.storage = [
      for (final d in st is List ? st : [st])
        if (d is Map) StorageInfo.fromJson(d.cast()),
    ];
    if (j['battery'] case final Map bat) {
      final full = (bat['full'] as num?)?.toDouble();
      final design = (bat['design'] as num?)?.toDouble();
      b.battery = BatteryInfo(
        percent: (bat['percent'] as num?)?.round(),
        charging: bat['charging'] as bool?,
        healthPercent: full != null && design != null && design > 0
            ? (full * 100 / design).round().clamp(0, 100)
            : null,
      );
    }
    if (j['health'] case final Map h) b.health = parseWinHealth(h.cast());
    final apps = j['apps'];
    final names = <String>{};
    b.apps = [
      for (final a in apps is List ? apps : const [])
        if (a is Map && a['name'] is String && names.add(a['name'] as String))
          AppInfo(a['name'] as String, a['version'] as String?),
    ];
  } catch (_) {}
  return b;
}

/// Owned games other launchers keep on this device (read-only): GOG
/// Galaxy (with any stores linked in it), the Epic launcher, and Heroic.
Future<List<GameInfo>> ownedGames() async {
  final out = <GameInfo>[];
  final env = Platform.environment;
  if (Platform.isWindows) {
    final pd = env['ProgramData'] ?? r'C:\ProgramData';
    final galaxy = '$pd\\GOG.com\\Galaxy\\storage\\galaxy-2.0.db';
    if (await File(galaxy).exists()) {
      // Off the UI thread: one query, but the file can be big.
      final rows = await Isolate.run(() => readSqlite(galaxy, galaxyQuery));
      out.addAll(parseGalaxyRows(rows ?? const []));
    }
    // Winhanced (Xbox mode): every store it knows, in one file.
    final local = env['LOCALAPPDATA'];
    if (local != null) {
      final wh = '$local\\Winhanced\\library.db';
      if (await File(wh).exists()) {
        final rows = await Isolate.run(
          () =>
              readSqlite(wh, winhancedQuery) ??
              readSqlite(wh, 'SELECT game_id, source, name FROM games'),
        );
        out.addAll(parseWinhancedRows(rows ?? const []));
      }
    }
    final cat = await _read(
      '$pd\\Epic\\EpicGamesLauncher\\Data\\Catalog\\catcache.bin',
    );
    if (cat != null) out.addAll(parseEpicCatcache(cat));
  }
  if (!Platform.isAndroid) {
    final home = env['HOME'] ?? env['USERPROFILE'] ?? '';
    final appData = env['APPDATA'];
    for (final dir in [
      '$home/.config/heroic/store_cache',
      '$home/.var/app/com.heroicgameslauncher.hgl/config/heroic/store_cache',
      if (appData != null) '$appData\\heroic\\store_cache',
    ]) {
      final sep = dir.contains('\\') ? '\\' : '/';
      final gog = await _read('$dir${sep}gog_library.json');
      if (gog != null) out.addAll(parseHeroic(gog, 'gog'));
      final epic = await _read('$dir${sep}legendary_library.json');
      if (epic != null) out.addAll(parseHeroic(epic, 'epic'));
    }
  }
  return out;
}

/// Installed Steam games from the local library files (read-only).
Future<List<GameInfo>> steamGames() async {
  final home = Platform.environment['HOME'] ?? '';
  final steamPath = Platform.isWindows ? await _steamPath() : null;
  final candidates = Platform.isWindows
      ? [
          if (steamPath != null) '$steamPath\\steamapps\\libraryfolders.vdf',
          r'C:\Program Files (x86)\Steam\steamapps\libraryfolders.vdf',
          r'C:\Program Files\Steam\steamapps\libraryfolders.vdf',
        ]
      : [
          '$home/.local/share/Steam/steamapps/libraryfolders.vdf',
          '$home/.steam/steam/steamapps/libraryfolders.vdf',
        ];
  final out = <String, GameInfo>{};
  for (final c in candidates) {
    final vdf = await _read(c);
    if (vdf == null) continue;
    for (final lib in steamLibraryPaths(vdf)) {
      final dir = Directory('$lib${Platform.pathSeparator}steamapps');
      try {
        await for (final f in dir.list()) {
          final name = f.uri.pathSegments.last;
          if (!name.startsWith('appmanifest_') || !name.endsWith('.acf')) {
            continue;
          }
          final m = steamManifest(await _read(f.path) ?? '');
          if (m == null || out.containsKey(m.id)) continue;
          // Steam's own tools (Proton, runtimes) aren't games.
          if (isSteamTool(m.title)) continue;
          out[m.id] = GameInfo(
            source: 'steam',
            id: m.id,
            title: m.title,
            sizeMb: m.sizeMb,
            installed: m.installed,
          );
        }
      } catch (_) {}
    }
    if (out.isNotEmpty) break;
  }
  return out.values.toList()..sort((a, b) => a.title.compareTo(b.title));
}

bool isSteamTool(String title) {
  final t = title.toLowerCase();
  return t.startsWith('proton ') ||
      t == 'proton experimental' ||
      t.startsWith('steam linux runtime') ||
      t.startsWith('steamworks common') ||
      t == 'steamvr';
}

/// Where Steam is installed (it can be on any drive).
Future<String?> _steamPath() async {
  final out = await _run('reg', [
    'query',
    r'HKCU\Software\Valve\Steam',
    '/v',
    'SteamPath',
  ]);
  final m = RegExp(r'SteamPath\s+REG_SZ\s+(.+)').firstMatch(out ?? '');
  return m?.group(1)?.trim().replaceAll('/', r'\');
}
