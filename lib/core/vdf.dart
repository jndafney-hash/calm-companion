/// Valve's KeyValues text format (libraryfolders.vdf, appmanifest_*.acf).
/// Pure Dart; read-only.
library;

/// Parses to nested maps: values are `String` or `Map<String, Object>`.
Map<String, Object> parseVdf(String text) {
  final tokens = <String>[];
  final re = RegExp(r'"((?:[^"\\]|\\.)*)"|([{}])');
  for (final m in re.allMatches(text)) {
    tokens.add(
      m.group(1) != null ? m.group(1)!.replaceAll(r'\\', r'\') : m.group(2)!,
    );
  }
  var i = 0;
  Map<String, Object> block() {
    final out = <String, Object>{};
    while (i < tokens.length) {
      final t = tokens[i++];
      if (t == '}') break;
      if (i >= tokens.length) break;
      final v = tokens[i++];
      if (v == '{') {
        out[t] = block();
      } else {
        out[t] = v;
      }
    }
    return out;
  }

  return block();
}

/// Library folder paths from libraryfolders.vdf.
List<String> steamLibraryPaths(String vdf) {
  final root = parseVdf(vdf);
  final lf = (root['libraryfolders'] ?? root['LibraryFolders']);
  if (lf is! Map<String, Object>) return const [];
  final out = <String>[];
  for (final v in lf.values) {
    if (v is Map<String, Object> && v['path'] is String) {
      out.add(v['path'] as String);
    } else if (v is String && (v.contains('/') || v.contains(r'\'))) {
      // Old format: "1" "D:\\SteamLibrary".
      out.add(v);
    }
  }
  return out;
}

/// One installed game from an appmanifest_*.acf, or null.
({String id, String title, int? sizeMb, bool installed})? steamManifest(
  String acf,
) {
  final root = parseVdf(acf);
  final s = root['AppState'];
  if (s is! Map<String, Object>) return null;
  final id = s['appid'], name = s['name'];
  if (id is! String || name is! String) return null;
  final flags = int.tryParse('${s['StateFlags'] ?? ''}') ?? 0;
  final bytes = int.tryParse('${s['SizeOnDisk'] ?? ''}');
  return (
    id: id,
    title: name,
    sizeMb: bytes == null ? null : (bytes / (1024 * 1024)).round(),
    installed: flags & 4 != 0,
  );
}
