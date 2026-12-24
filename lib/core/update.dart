import 'dart:typed_data';

/// Build 9: updates from cc's own GitHub release, only when you press
/// "Check for updates". Nothing about you is sent; each download is
/// checked against the SHA-256 that CI published before it's used.

const versionUrl =
    'https://github.com/jndafney-hash/calm-companion/releases/download/latest/version.json';

/// What `version.json` offers for this system.
class UpdateInfo {
  const UpdateInfo(this.build, this.url, this.sha256);
  final int build;
  final String url;
  final String sha256;
}

/// [os]: windows, linux (AppImage) or android. Null when the file is
/// broken, has nothing for [os], or points somewhere other than GitHub.
UpdateInfo? parseVersion(Object? j, String os) {
  if (j is! Map || j['build'] is! int) return null;
  final key = switch (os) {
    'windows' => 'windows',
    'linux' => 'appimage',
    'android' => 'apk',
    _ => '',
  };
  final url = j[key], sum = j['${key}Sha256'];
  if (url is! String || sum is! String) return null;
  final u = Uri.tryParse(url);
  if (u == null || u.scheme != 'https' || u.host != 'github.com') return null;
  if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(sum)) return null;
  return UpdateInfo(j['build'] as int, url, sum);
}

/// SHA-256 of [data], lowercase hex.
String sha256Hex(List<int> data) {
  const k = <int>[
    0x428a2f98,
    0x71374491,
    0xb5c0fbcf,
    0xe9b5dba5,
    0x3956c25b,
    0x59f111f1,
    0x923f82a4,
    0xab1c5ed5,
    0xd807aa98,
    0x12835b01,
    0x243185be,
    0x550c7dc3,
    0x72be5d74,
    0x80deb1fe,
    0x9bdc06a7,
    0xc19bf174,
    0xe49b69c1,
    0xefbe4786,
    0x0fc19dc6,
    0x240ca1cc,
    0x2de92c6f,
    0x4a7484aa,
    0x5cb0a9dc,
    0x76f988da,
    0x983e5152,
    0xa831c66d,
    0xb00327c8,
    0xbf597fc7,
    0xc6e00bf3,
    0xd5a79147,
    0x06ca6351,
    0x14292967,
    0x27b70a85,
    0x2e1b2138,
    0x4d2c6dfc,
    0x53380d13,
    0x650a7354,
    0x766a0abb,
    0x81c2c92e,
    0x92722c85,
    0xa2bfe8a1,
    0xa81a664b,
    0xc24b8b70,
    0xc76c51a3,
    0xd192e819,
    0xd6990624,
    0xf40e3585,
    0x106aa070,
    0x19a4c116,
    0x1e376c08,
    0x2748774c,
    0x34b0bcb5,
    0x391c0cb3,
    0x4ed8aa4a,
    0x5b9cca4f,
    0x682e6ff3,
    0x748f82ee,
    0x78a5636f,
    0x84c87814,
    0x8cc70208,
    0x90befffa,
    0xa4506ceb,
    0xbef9a3f7,
    0xc67178f2,
  ];
  final h = Uint32List.fromList([
    0x6a09e667,
    0xbb67ae85,
    0x3c6ef372,
    0xa54ff53a,
    0x510e527f,
    0x9b05688c,
    0x1f83d9ab,
    0x5be0cd19,
  ]);
  final len = data.length;
  final padded = Uint8List(((len + 9 + 63) ~/ 64) * 64)..setRange(0, len, data);
  padded[len] = 0x80;
  final bits = ByteData.sublistView(padded);
  bits.setUint32(padded.length - 8, (len * 8) ~/ 0x100000000);
  bits.setUint32(padded.length - 4, (len * 8) & 0xffffffff);
  final w = Uint32List(64);
  int rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & 0xffffffff;
  for (var o = 0; o < padded.length; o += 64) {
    for (var i = 0; i < 16; i++) {
      w[i] = bits.getUint32(o + i * 4);
    }
    for (var i = 16; i < 64; i++) {
      final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >> 3);
      final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
    }
    var a = h[0], b = h[1], c = h[2], d = h[3];
    var e = h[4], f = h[5], g = h[6], hh = h[7];
    for (var i = 0; i < 64; i++) {
      final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      final ch = (e & f) ^ (~e & 0xffffffff & g);
      final t1 = (hh + s1 + ch + k[i] + w[i]) & 0xffffffff;
      final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final t2 = (s0 + maj) & 0xffffffff;
      hh = g;
      g = f;
      f = e;
      e = (d + t1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & 0xffffffff;
    }
    h[0] += a;
    h[1] += b;
    h[2] += c;
    h[3] += d;
    h[4] += e;
    h[5] += f;
    h[6] += g;
    h[7] += hh;
  }
  return [for (final x in h) x.toRadixString(16).padLeft(8, '0')].join();
}
