/// Parsers for Linux/Android text files. Pure Dart, tested with fixtures.
library;

import '../core/report.dart';

Map<String, String> parseOsRelease(String text) {
  final out = <String, String>{};
  for (final line in text.split('\n')) {
    final i = line.indexOf('=');
    if (i <= 0) continue;
    var v = line.substring(i + 1).trim();
    if (v.length >= 2 && (v.startsWith('"') || v.startsWith("'"))) {
      v = v.substring(1, v.length - 1);
    }
    out[line.substring(0, i).trim()] = v;
  }
  return out;
}

String? cpuModel(String cpuinfo) {
  for (final key in ['model name', 'Hardware', 'Processor']) {
    for (final line in cpuinfo.split('\n')) {
      final i = line.indexOf(':');
      if (i < 0) continue;
      if (line.substring(0, i).trim() == key) {
        final v = line.substring(i + 1).trim();
        if (v.isNotEmpty) return v;
      }
    }
  }
  return null;
}

int? memTotalMb(String meminfo) {
  final m = RegExp(r'MemTotal:\s+(\d+)\s*kB').firstMatch(meminfo);
  return m == null ? null : (int.parse(m.group(1)!) / 1024).round();
}

/// `df -kP` (or Android's `df -k`): real disks only, sizes in MB.
List<StorageInfo> parseDf(String text) {
  final out = <StorageInfo>[];
  final seen = <String>{};
  for (final line in text.split('\n').skip(1)) {
    final p = line.trim().split(RegExp(r'\s+'));
    if (p.length < 6) continue;
    final fs = p[0], mount = p.sublist(5).join(' ');
    final total = int.tryParse(p[1]), avail = int.tryParse(p[3]);
    if (total == null || avail == null || total < 1024 * 1024) continue;
    if (fs.startsWith('tmpfs') ||
        fs.startsWith('devtmpfs') ||
        fs == 'overlay' ||
        fs.startsWith('efivarfs') ||
        mount.startsWith('/boot') ||
        (mount.startsWith('/run') && !mount.startsWith('/run/media')) ||
        mount.startsWith('/sys') ||
        mount.startsWith('/proc') ||
        mount.startsWith('/dev') ||
        mount.startsWith('/var/lib/') ||
        mount.startsWith('/snap')) {
      continue;
    }
    // One entry per device (SteamOS mounts /home and /var from one disk).
    if (!seen.add(fs)) continue;
    out.add(StorageInfo(mount, (total / 1024).round(), (avail / 1024).round()));
  }
  return out;
}

/// `MemAvailable` in /proc/meminfo, in MB.
int? memAvailableMb(String meminfo) {
  final m = RegExp(r'MemAvailable:\s+(\d+)\s*kB').firstMatch(meminfo);
  return m == null ? null : (int.parse(m.group(1)!) / 1024).round();
}

/// /proc/uptime ("12345.67 ...") in whole minutes.
int? uptimeMinutes(String text) {
  final s = double.tryParse(text.trim().split(RegExp(r'\s+')).first);
  return s == null ? null : s ~/ 60;
}
