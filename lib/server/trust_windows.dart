import 'dart:convert';
import 'dart:io';

import '../core/trust.dart';

/// The network [ip] is on (Windows only), or null.
Future<NetworkInfo?> networkFor(String ip) async {
  if (!Platform.isWindows || !isPrivateIPv4(ip)) return null;
  try {
    final r = await Process.run('powershell', [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      "Get-NetIPConfiguration | Where-Object { \$_.IPv4Address.IPAddress "
          "-contains '$ip' } | ForEach-Object { [pscustomobject]@{ "
          "name = \$_.NetProfile.Name; "
          "cat = [string]\$_.NetProfile.NetworkCategory; "
          "gw = [string](\$_.IPv4DefaultGateway | Select-Object -First 1)"
          ".NextHop } } | ConvertTo-Json -Compress",
    ]).timeout(const Duration(seconds: 15));
    if (r.exitCode != 0) return null;
    return NetworkInfo.fromJson(jsonDecode('${r.stdout}'.trim()));
  } catch (_) {
    return null;
  }
}

/// Runs netsh elevated; Windows asks the user first. true if it worked.
Future<bool> runElevatedNetsh(List<String> args) async {
  if (!Platform.isWindows) return false;
  try {
    final r = await Process.run('powershell', [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      elevatedNetsh(args),
    ]).timeout(const Duration(minutes: 2));
    return r.exitCode == 0;
  } catch (_) {
    return false;
  }
}
