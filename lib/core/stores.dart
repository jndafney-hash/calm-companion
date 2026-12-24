import 'dart:convert';

import 'report.dart';

/// Owned games from other launchers' local files (read-only), sent with
/// `installed: false` unless the launcher says otherwise. Pure parsers.

/// GOG Galaxy's `galaxy-2.0.db`: rows of (releaseKey, pieceType, value)
/// for games in `GameLinks` (your whole Galaxy library, including stores
/// you linked inside Galaxy). releaseKey looks like `gog_1207658924`,
/// `epic_<app>`, `xboxone_<id>`, `psn_<id>`, `steam_<appid>`.
const galaxyQuery = '''
SELECT gp.releaseKey, t.type, gp.value
FROM GamePieces gp
JOIN GamePieceTypes t ON t.id = gp.gamePieceTypeId
WHERE t.type IN ('title', 'originalTitle')
  AND gp.releaseKey IN (SELECT releaseKey FROM GameLinks)
''';

const _galaxySources = {
  'gog': 'gog',
  'epic': 'epic',
  'xboxone': 'xbox',
  'xbox': 'xbox',
  'psn': 'playstation',
  'steam': 'steam',
  'uplay': 'ubisoft',
  'origin': 'ea',
  'battlenet': 'battlenet',
  'amazon': 'amazon',
};

List<GameInfo> parseGalaxyRows(Iterable<List<String>> rows) {
  final titles = <String, String>{};
  final original = <String, String>{};
  for (final r in rows) {
    if (r.length < 3) continue;
    String? t;
    try {
      final j = jsonDecode(r[2]);
      t = j is Map ? j['title'] as String? : null;
    } on FormatException {
      t = null;
    }
    if (t == null || t.trim().isEmpty) continue;
    (r[1] == 'title' ? titles : original)[r[0]] = t.trim();
  }
  final out = <GameInfo>[];
  for (final key in {...titles.keys, ...original.keys}) {
    final cut = key.indexOf('_');
    if (cut <= 0) continue;
    final source = _galaxySources[key.substring(0, cut)];
    if (source == null) continue;
    out.add(
      GameInfo(
        source: source,
        id: key.substring(cut + 1),
        title: titles[key] ?? original[key]!,
        installed: false,
      ),
    );
  }
  out.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
  return out;
}

/// Epic launcher's `catcache.bin`: base64 of a JSON list of catalog items
/// for what the account owns. Keeps base games (no DLC, no add-ons).
List<GameInfo> parseEpicCatcache(String text) {
  Object? j;
  try {
    j = jsonDecode(utf8.decode(base64Decode(text.trim())));
  } on FormatException {
    return const [];
  }
  if (j is! List) return const [];
  final seen = <String>{};
  final out = <GameInfo>[];
  for (final i in j) {
    if (i is! Map || i['title'] is! String) continue;
    if (i['mainGameItem'] != null) continue; // DLC
    final cats = [
      for (final c in (i['categories'] as List?) ?? const [])
        if (c is Map) '${c['path']}',
    ];
    if (!cats.contains('games') || cats.contains('addons')) continue;
    final id = '${i['namespace'] ?? ''}:${i['id'] ?? ''}';
    if (!seen.add(id)) continue;
    out.add(
      GameInfo(
        source: 'epic',
        id: id,
        title: i['title'] as String,
        installed: false,
      ),
    );
  }
  return out;
}

/// Heroic (SteamOS / Linux / Windows): `store_cache/gog_library.json`
/// (`games`) and `legendary_library.json` (`library`).
List<GameInfo> parseHeroic(String text, String source) {
  Object? j;
  try {
    j = jsonDecode(text);
  } on FormatException {
    return const [];
  }
  final list = j is Map ? (j['games'] ?? j['library']) : null;
  if (list is! List) return const [];
  return [
    for (final g in list)
      if (g is Map && g['title'] is String && g['app_name'] != null)
        GameInfo(
          source: source,
          id: '${g['app_name']}',
          title: g['title'] as String,
          installed: g['is_installed'] == true,
        ),
  ];
}

/// One list: installed copies win, then the first launcher seen.
List<GameInfo> mergeGames(List<GameInfo> games) {
  final by = <String, GameInfo>{};
  for (final g in games) {
    final k = '${g.source}:${g.id}';
    final had = by[k];
    if (had == null || (g.installed && !had.installed)) by[k] = g;
  }
  return by.values.toList();
}

/// Winhanced's library (all your stores, as Winhanced sees them).
/// Only these columns; Apps and XCloud rows aren't games.
const winhancedQuery = '''
SELECT game_id, source, name, is_installed FROM games
WHERE coalesce(is_hidden, 0) = 0
''';

List<GameInfo> parseWinhancedRows(Iterable<List<String>> rows) => [
  for (final r in rows)
    if (r.length >= 3 &&
        r[2].trim().isNotEmpty &&
        !const {'apps', 'xcloud'}.contains(r[1].toLowerCase()))
      GameInfo(
        source: r[1].toLowerCase(),
        id: r[0],
        title: r[2].trim(),
        installed: r.length < 4 || r[3] == '1' || r[3].toLowerCase() == 'true',
      ),
];
