/// Answers Calm Tasks on the local network (see PROTOCOL.md).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../core/pairing.dart';
import '../core/print_helper.dart';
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
    this.print,
  });

  /// Build 16: opens models in Bambu Studio and design links in the
  /// browser (null on devices that can't).
  final PrintHandler? print;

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
      if (req.uri.path.startsWith('/v1/print')) {
        await _print(req, res);
      } else if (req.method != 'GET') {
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

  bool _authorized(HttpRequest req) {
    final auth = req.headers.value(HttpHeaders.authorizationHeader) ?? '';
    final given = auth.startsWith('Bearer ') ? auth.substring(7).trim() : '';
    return tokensMatch(given, token());
  }

  /// Build 16: `GET /v1/print`, `POST /v1/print/model?name=`,
  /// `POST /v1/print/link` (see PROTOCOL.md).
  Future<void> _print(HttpRequest req, HttpResponse res) async {
    final p = print;
    if (!_authorized(req)) {
      await req.drain<void>();
      res.statusCode = HttpStatus.unauthorized;
      return;
    }
    if (p == null) {
      await req.drain<void>();
      res.statusCode = HttpStatus.notFound;
      return;
    }
    final path = req.uri.path;
    if (req.method == 'GET' && path == '/v1/print') {
      res.write(jsonEncode(p.info()));
      return;
    }
    if (req.method != 'POST') {
      await req.drain<void>();
      res.statusCode = HttpStatus.methodNotAllowed;
      return;
    }
    if (path == '/v1/print/model') {
      final name = modelFileName(req.uri.queryParameters['name'] ?? '');
      final len = req.contentLength;
      if (name == null || len > maxModelBytes) {
        await req.drain<void>();
        res.statusCode = HttpStatus.badRequest;
        res.write(jsonEncode({'error': 'Not a model file, or too big'}));
        return;
      }
      final bytes = BytesBuilder(copy: false);
      await for (final c in req) {
        bytes.add(c);
        if (bytes.length > maxModelBytes) {
          res.statusCode = HttpStatus.requestEntityTooLarge;
          return;
        }
      }
      final all = bytes.takeBytes();
      if (!looksLikeModel(name, all.take(84).toList())) {
        res.statusCode = HttpStatus.badRequest;
        res.write(jsonEncode({'error': 'That file isn’t a $name model'}));
        return;
      }
      final err = await p.openModel(name, all);
      res.write(jsonEncode({'ok': err == null, 'message': ?err}));
      return;
    }
    if (path == '/v1/print/link') {
      final raw = BytesBuilder(copy: false);
      await for (final c in req) {
        raw.add(c);
        if (raw.length > 4096) {
          res.statusCode = HttpStatus.requestEntityTooLarge;
          return;
        }
      }
      final body = utf8.decode(raw.takeBytes(), allowMalformed: true);
      Object? j;
      try {
        j = jsonDecode(body);
      } on Object {
        j = null;
      }
      final url = j is Map && j['url'] is String
          ? designUrl(j['url'] as String)
          : null;
      if (url == null) {
        res.statusCode = HttpStatus.badRequest;
        res.write(jsonEncode({'error': 'Only MakerWorld or Printables links'}));
        return;
      }
      res.write(jsonEncode({'ok': await p.openLink(url)}));
      return;
    }
    await req.drain<void>();
    res.statusCode = HttpStatus.notFound;
  }
}

/// What the print endpoints do (real: `collect/print_tools.dart`).
class PrintHandler {
  const PrintHandler({
    required this.info,
    required this.openModel,
    required this.openLink,
  });
  final Map<String, Object?> Function() info;
  final Future<String?> Function(String name, List<int> bytes) openModel;
  final Future<bool> Function(Uri url) openLink;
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
