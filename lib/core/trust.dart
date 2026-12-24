/// Trusted networks (build 3): a phone's hotspot. Windows calls a hotspot
/// a Public network and its firewall blocks Calm Companion there. Trusting
/// it adds ONE firewall rule that lets in only the phone itself (the
/// hotspot's gateway) on Calm Companion's port. Pure Dart.
library;

class TrustedNetwork {
  const TrustedNetwork(this.name, this.gateway);
  final String name;
  final String gateway;

  /// The firewall rule's name: letters, digits, spaces, - and _ only.
  String get ruleName => 'Calm Companion trusted ${safeName(name)}';

  Map<String, Object?> toJson() => {'name': name, 'gateway': gateway};

  static TrustedNetwork? fromJson(Object? j) {
    if (j is! Map || j['name'] is! String || j['gateway'] is! String) {
      return null;
    }
    final g = j['gateway'] as String;
    if (!isPrivateIPv4(g)) return null;
    return TrustedNetwork(j['name'] as String, g);
  }
}

String safeName(String s) {
  final t = s.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').trim();
  return t.isEmpty ? 'hotspot' : (t.length > 40 ? t.substring(0, 40) : t);
}

bool isPrivateIPv4(String ip) {
  final o = ip.split('.').map(int.tryParse).toList();
  if (o.length != 4 || o.any((x) => x == null || x < 0 || x > 255)) {
    return false;
  }
  final n = o.cast<int>();
  return n[0] == 10 ||
      (n[0] == 192 && n[1] == 168) ||
      (n[0] == 172 && n[1] >= 16 && n[1] <= 31);
}

/// The network this device's LAN address is on, as Windows sees it.
class NetworkInfo {
  const NetworkInfo({
    required this.name,
    required this.category,
    required this.gateway,
  });
  final String name;

  /// Public, Private or DomainAuthenticated.
  final String category;
  final String gateway;

  bool get isPublic => category.toLowerCase() == 'public';

  static NetworkInfo? fromJson(Object? j) {
    if (j is List && j.isNotEmpty) j = j.first;
    if (j is! Map) return null;
    final name = '${j['name'] ?? ''}'.trim();
    final cat = '${j['cat'] ?? ''}'.trim();
    final gw = '${j['gw'] ?? ''}'.trim();
    if (name.isEmpty) return null;
    return NetworkInfo(name: name, category: cat, gateway: gw);
  }
}

/// netsh arguments to add the rule: inbound TCP on [port], from the
/// gateway only, for this program only.
List<String> addRuleArgs(TrustedNetwork t, int port, String exe) => [
  'advfirewall',
  'firewall',
  'add',
  'rule',
  'name=${t.ruleName}',
  'dir=in',
  'action=allow',
  'protocol=TCP',
  'localport=$port',
  'remoteip=${t.gateway}',
  'profile=public,private',
  'program=$exe',
];

List<String> deleteRuleArgs(TrustedNetwork t) => [
  'advfirewall',
  'firewall',
  'delete',
  'rule',
  'name=${t.ruleName}',
];

/// One PowerShell line that runs netsh elevated (one Windows prompt).
/// Values with spaces become key="value", as netsh expects; the whole
/// argument string is single-quoted for PowerShell.
String elevatedNetsh(List<String> args) {
  final parts = [
    for (final a in args)
      if (a.contains(' ') && a.contains('='))
        '${a.substring(0, a.indexOf('='))}="${a.substring(a.indexOf('=') + 1)}"'
      else
        a,
  ];
  final line = parts.join(' ').replaceAll("'", "''");
  return "Start-Process -FilePath netsh -Verb RunAs -Wait "
      "-WindowStyle Hidden -ArgumentList '$line'";
}
