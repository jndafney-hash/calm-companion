/// Pairing link and token (see PROTOCOL.md). Pure Dart.
library;

import 'dart:convert';
import 'dart:math';

const defaultPort = 47823;

/// 32 random bytes, base64url without padding.
String newToken([Random? random]) {
  final r = random ?? Random.secure();
  final bytes = List<int>.generate(32, (_) => r.nextInt(256));
  return base64Url.encode(bytes).replaceAll('=', '');
}

class Pairing {
  const Pairing({
    required this.host,
    required this.port,
    required this.token,
    required this.name,
  });
  final String host;
  final int port;
  final String token;
  final String name;

  Uri toUri() => Uri(
    scheme: 'calmcompanion',
    host: 'pair',
    queryParameters: {'v': '1', 'h': host, 'p': '$port', 't': token, 'n': name},
  );

  static Pairing? parse(String text) {
    final u = Uri.tryParse(text.trim());
    if (u == null || u.scheme != 'calmcompanion' || u.host != 'pair') {
      return null;
    }
    final q = u.queryParameters;
    final port = int.tryParse(q['p'] ?? '');
    if (q['h'] == null || port == null || (q['t'] ?? '').isEmpty) return null;
    return Pairing(
      host: q['h']!,
      port: port,
      token: q['t']!,
      name: q['n'] ?? '',
    );
  }
}

/// Same length check plus compare every byte: no early exit.
bool tokensMatch(String a, String b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return diff == 0;
}
