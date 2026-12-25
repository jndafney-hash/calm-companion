/// Answers Calm Tasks on the local network (see PROTOCOL.md).
library;

import 'dart:convert';
import 'dart:io';

import '../core/pairing.dart';
import '../core/report.dart';

class CompanionServer {
  CompanionServer({
    required this.token,
    required this.name,
    required this.kind,
    required this.report,
    this.onRequest,
    this.setup,
    this.apps,
  });

  /// Current token (changes when the user forgets phones).
  String Function() token;
  String Function() name;
  final String kind;

  /// Builds a fresh report for each authorized request.
  final Future<DeviceReport> Function() report;

  /// Build 15: how cc itself is set up (build, updates, background, ROM
  /// folders), sent with the report as `companion`.
  final Map<String, Object?> Function()? setup;

  /// Build 15: every app on the device, for "+ App" on the phone.
  final Future<List<AppInfo>> Function()? apps;

  /// Called after each authorized report (for "last asked" in the UI).
  final void Function(String remote)? onRequest;

  HttpServer? _server;
  int? get port => _server?.port;

  /// Listens on all interfaces at [preferredPort], or the next free one.
  Future<int> start({
    int preferredPort = defaultPort,
    bool loopbackOnly = false,
  }) async {
    final address = loopbackOnly
        ? InternetAddress.loopbackIPv4
        : InternetAddress.anyIPv4;
    for (var p = preferredPort; p < preferredPort + 20; p++) {
      try {
        _server = await HttpServer.bind(address, p);
        break;
      } on SocketException {
        continue;
      }
    }
    _server ??= await HttpServer.bind(address, 0);
    _server!.listen(_handle, onError: (_) {});
    return _server!.port;
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    try {
      res.headers.contentType = ContentType.json;
      if (req.method != 'GET') {
        res.statusCode = HttpStatus.methodNotAllowed;
      } else if (req.uri.path == '/v1/hello') {
        res.write(
          jsonEncode({
            'protocol': protocolVersion,
            'app': 'calm-companion',
            'name': name(),
            'kind': kind,
          }),
        );
      } else if (req.uri.path == '/v1/report' || req.uri.path == '/v1/apps') {
        final auth = req.headers.value(HttpHeaders.authorizationHeader) ?? '';
        final given = auth.startsWith('Bearer ')
            ? auth.substring(7).trim()
            : '';
        if (!tokensMatch(given, token())) {
          res.statusCode = HttpStatus.unauthorized;
        } else if (req.uri.path == '/v1/apps') {
          final list = await (apps?.call() ?? Future.value(<AppInfo>[]));
          res.write(
            jsonEncode({
              'apps': [for (final a in list) a.toJson()],
            }),
          );
        } else {
          final r = await report();
          res.write(jsonEncode({...r.toJson(), 'companion': ?setup?.call()}));
          onRequest?.call(req.connectionInfo?.remoteAddress.address ?? '');
        }
      } else {
        res.statusCode = HttpStatus.notFound;
      }
    } catch (_) {
      res.statusCode = HttpStatus.internalServerError;
    } finally {
      await res.close();
    }
  }
}

/// The address phones on the same Wi-Fi can reach: a private IPv4,
/// preferring 192.168.x, then 10.x, then 172.16–31.x.
Future<String?> localAddress() async {
  try {
    final all = await NetworkInterface.list(type: InternetAddressType.IPv4);
    final ips = [
      for (final i in all)
        for (final a in i.addresses)
          if (!a.isLoopback) a.address,
    ];
    return pickLanAddress(ips);
  } catch (_) {
    return null;
  }
}

String? pickLanAddress(List<String> ips) {
  int rank(String ip) {
    if (ip.startsWith('192.168.')) return 0;
    if (ip.startsWith('10.')) return 1;
    final m = RegExp(r'^172\.(\d+)\.').firstMatch(ip);
    if (m != null) {
      final b = int.parse(m.group(1)!);
      if (b >= 16 && b <= 31) return 2;
    }
    return 9;
  }

  final ok = [
    for (final ip in ips)
      if (rank(ip) < 9) ip,
  ]..sort((a, b) => rank(a).compareTo(rank(b)));
  return ok.firstOrNull;
}
