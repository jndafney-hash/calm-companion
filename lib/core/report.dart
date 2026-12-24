/// The device report Calm Tasks reads (see PROTOCOL.md). Pure Dart.
library;

const protocolVersion = 1;

class StorageInfo {
  const StorageInfo(this.mount, this.totalMb, this.freeMb);
  final String mount;
  final int totalMb;
  final int freeMb;

  Map<String, Object?> toJson() => {
    'mount': mount,
    'totalMb': totalMb,
    'freeMb': freeMb,
  };

  static StorageInfo fromJson(Map<String, Object?> j) => StorageInfo(
    '${j['mount'] ?? ''}',
    _int(j['totalMb']) ?? 0,
    _int(j['freeMb']) ?? 0,
  );
}

class BatteryInfo {
  const BatteryInfo({this.percent, this.charging, this.healthPercent});
  final int? percent;
  final bool? charging;
  final int? healthPercent;

  Map<String, Object?> toJson() => {
    'percent': ?percent,
    'charging': ?charging,
    'healthPercent': ?healthPercent,
  };

  static BatteryInfo fromJson(Map<String, Object?> j) => BatteryInfo(
    percent: _int(j['percent']),
    charging: j['charging'] is bool ? j['charging'] as bool : null,
    healthPercent: _int(j['healthPercent']),
  );
}

/// Build 7: how the device is doing right now, read on the device
/// itself. Anything it can't read is left out.
class DiskHealth {
  const DiskHealth(this.name, {this.status, this.wearPercent, this.tempC});
  final String name;

  /// Healthy | Warning | Unhealthy (as the OS reports it)
  final String? status;
  final int? wearPercent;
  final int? tempC;

  Map<String, Object?> toJson() => {
    'name': name,
    'status': ?status,
    'wearPercent': ?wearPercent,
    'tempC': ?tempC,
  };

  static DiskHealth fromJson(Map<String, Object?> j) => DiskHealth(
    '${j['name'] ?? ''}',
    status: j['status'] is String ? j['status'] as String : null,
    wearPercent: _int(j['wearPercent']),
    tempC: _int(j['tempC']),
  );
}

class HealthInfo {
  const HealthInfo({
    this.cpuTempC,
    this.gpuTempC,
    this.batteryTempC,
    this.cpuLoadPercent,
    this.ramFreeMb,
    this.uptimeMin,
    this.batteryCycles,
    this.disks = const [],
  });
  final int? cpuTempC;
  final int? gpuTempC;
  final int? batteryTempC;
  final int? cpuLoadPercent;
  final int? ramFreeMb;
  final int? uptimeMin;
  final int? batteryCycles;
  final List<DiskHealth> disks;

  bool get isEmpty =>
      cpuTempC == null &&
      gpuTempC == null &&
      batteryTempC == null &&
      cpuLoadPercent == null &&
      ramFreeMb == null &&
      uptimeMin == null &&
      batteryCycles == null &&
      disks.isEmpty;

  Map<String, Object?> toJson() => {
    'cpuTempC': ?cpuTempC,
    'gpuTempC': ?gpuTempC,
    'batteryTempC': ?batteryTempC,
    'cpuLoadPercent': ?cpuLoadPercent,
    'ramFreeMb': ?ramFreeMb,
    'uptimeMin': ?uptimeMin,
    'batteryCycles': ?batteryCycles,
    if (disks.isNotEmpty) 'disks': [for (final d in disks) d.toJson()],
  };

  static HealthInfo fromJson(Map<String, Object?> j) => HealthInfo(
    cpuTempC: _int(j['cpuTempC']),
    gpuTempC: _int(j['gpuTempC']),
    batteryTempC: _int(j['batteryTempC']),
    cpuLoadPercent: _int(j['cpuLoadPercent']),
    ramFreeMb: _int(j['ramFreeMb']),
    uptimeMin: _int(j['uptimeMin']),
    batteryCycles: _int(j['batteryCycles']),
    disks: [
      if (j['disks'] case final List l)
        for (final e in l)
          if (e is Map) DiskHealth.fromJson(e.cast()),
    ],
  );
}

class AppInfo {
  const AppInfo(this.name, [this.version]);
  final String name;
  final String? version;

  Map<String, Object?> toJson() => {'name': name, 'version': ?version};

  static AppInfo fromJson(Map<String, Object?> j) =>
      AppInfo('${j['name'] ?? ''}', j['version'] as String?);
}

class GameInfo {
  const GameInfo({
    required this.source,
    required this.id,
    required this.title,
    this.sizeMb,
    this.installed = true,
  });
  final String source;
  final String id;
  final String title;
  final int? sizeMb;
  final bool installed;

  Map<String, Object?> toJson() => {
    'source': source,
    'id': id,
    'title': title,
    'sizeMb': ?sizeMb,
    'installed': installed,
  };

  static GameInfo fromJson(Map<String, Object?> j) => GameInfo(
    source: '${j['source'] ?? ''}',
    id: '${j['id'] ?? ''}',
    title: '${j['title'] ?? ''}',
    sizeMb: _int(j['sizeMb']),
    installed: j['installed'] != false,
  );
}

class RomFolder {
  const RomFolder(this.system, this.folder, this.count, this.sizeMb);
  final String system;
  final String folder;
  final int count;
  final int sizeMb;

  Map<String, Object?> toJson() => {
    'system': system,
    'folder': folder,
    'count': count,
    'sizeMb': sizeMb,
  };

  static RomFolder fromJson(Map<String, Object?> j) => RomFolder(
    '${j['system'] ?? ''}',
    '${j['folder'] ?? ''}',
    _int(j['count']) ?? 0,
    _int(j['sizeMb']) ?? 0,
  );
}

class DeviceReport {
  const DeviceReport({
    required this.at,
    required this.deviceId,
    required this.name,
    required this.kind,
    this.os,
    this.osVersion,
    this.maker,
    this.model,
    this.cpu,
    this.ramMb,
    this.storage = const [],
    this.battery,
    this.health,
    this.apps = const [],
    this.games = const [],
    this.roms = const [],
  });

  final DateTime at;
  final String deviceId;
  final String name;

  /// windows | steamos | linux | android | handheld
  final String kind;
  final String? os;
  final String? osVersion;
  final String? maker;
  final String? model;
  final String? cpu;
  final int? ramMb;
  final List<StorageInfo> storage;
  final BatteryInfo? battery;
  final HealthInfo? health;
  final List<AppInfo> apps;
  final List<GameInfo> games;
  final List<RomFolder> roms;

  Map<String, Object?> toJson() => {
    'protocol': protocolVersion,
    'at': at.toUtc().toIso8601String(),
    'deviceId': deviceId,
    'name': name,
    'kind': kind,
    'os': ?os,
    'osVersion': ?osVersion,
    'maker': ?maker,
    'model': ?model,
    'cpu': ?cpu,
    'ramMb': ?ramMb,
    'storage': [for (final s in storage) s.toJson()],
    'battery': ?battery?.toJson(),
    if (health != null && !health!.isEmpty) 'health': health!.toJson(),
    'apps': [for (final a in apps) a.toJson()],
    'games': [for (final g in games) g.toJson()],
    'roms': [for (final r in roms) r.toJson()],
  };

  static DeviceReport fromJson(Map<String, Object?> j) {
    List<Map<String, Object?>> list(String k) => [
      if (j[k] case final List l)
        for (final e in l)
          if (e is Map) e.cast<String, Object?>(),
    ];
    return DeviceReport(
      at:
          DateTime.tryParse('${j['at']}') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      deviceId: '${j['deviceId'] ?? ''}',
      name: '${j['name'] ?? ''}',
      kind: '${j['kind'] ?? ''}',
      os: j['os'] as String?,
      osVersion: j['osVersion'] as String?,
      maker: j['maker'] as String?,
      model: j['model'] as String?,
      cpu: j['cpu'] as String?,
      ramMb: _int(j['ramMb']),
      storage: [for (final s in list('storage')) StorageInfo.fromJson(s)],
      battery: j['battery'] is Map
          ? BatteryInfo.fromJson((j['battery'] as Map).cast())
          : null,
      health: j['health'] is Map
          ? HealthInfo.fromJson((j['health'] as Map).cast())
          : null,
      apps: [for (final a in list('apps')) AppInfo.fromJson(a)],
      games: [for (final g in list('games')) GameInfo.fromJson(g)],
      roms: [for (final r in list('roms')) RomFolder.fromJson(r)],
    );
  }
}

int? _int(Object? v) => switch (v) {
  int i => i,
  num n => n.round(),
  String s => int.tryParse(s),
  _ => null,
};
