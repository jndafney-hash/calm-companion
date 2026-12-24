/// ROM folders: each folder the user adds is either one system's folder
/// or a parent of system folders (roms/snes, roms/psx, …).
library;

import 'dart:io';

import '../core/report.dart';

/// File types that are never games (art, saves, configs, lists).
const _notRoms = {
  'png',
  'jpg',
  'jpeg',
  'gif',
  'webp',
  'bmp',
  'mp4',
  'txt',
  'xml',
  'json',
  'srm',
  'sav',
  'state',
  'cfg',
  'ini',
  'db',
  'nfo',
  'md',
  'log',
  'pdf',
  'auto',
  'dat',
  'html',
  'ds_store',
  'ignore',
  'keep',
  'lpl',
};

bool looksLikeRom(String name) {
  if (name.startsWith('.')) return false;
  final dot = name.lastIndexOf('.');
  if (dot <= 0) return false;
  return !_notRoms.contains(name.substring(dot + 1).toLowerCase());
}

Future<List<RomFolder>> scanRomFolders(List<String> folders) async {
  final out = <RomFolder>[];
  for (final f in folders) {
    final dir = Directory(f);
    try {
      if (!await dir.exists()) continue;
      final own = await _count(dir, deep: false);
      final subs = <RomFolder>[];
      await for (final e in dir.list(followLinks: false)) {
        if (e is! Directory) continue;
        final name = e.uri.pathSegments.where((s) => s.isNotEmpty).last;
        if (name.startsWith('.') || name == 'media' || name == 'images') {
          continue;
        }
        final c = await _count(e, deep: true);
        if (c.$1 > 0) {
          subs.add(RomFolder(name.toLowerCase(), e.path, c.$1, c.$2));
        }
      }
      if (subs.isNotEmpty) {
        out.addAll(subs);
      } else if (own.$1 > 0) {
        final name = dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
        out.add(RomFolder(name.toLowerCase(), dir.path, own.$1, own.$2));
      }
    } catch (_) {}
  }
  out.sort((a, b) => a.system.compareTo(b.system));
  return out;
}

/// (count, size in MB). Deep counts at most 3 levels (multi-disc folders).
Future<(int, int)> _count(Directory d, {required bool deep}) async {
  var n = 0, bytes = 0;
  Future<void> walk(Directory x, int depth) async {
    await for (final e in x.list(followLinks: false)) {
      if (e is File) {
        final name = e.uri.pathSegments.last;
        if (looksLikeRom(name)) {
          n++;
          try {
            bytes += await e.length();
          } catch (_) {}
        }
      } else if (e is Directory && deep && depth < 3) {
        final name = e.uri.pathSegments.where((s) => s.isNotEmpty).last;
        if (!name.startsWith('.') && name != 'media' && name != 'images') {
          await walk(e, depth + 1);
        }
      }
    }
  }

  try {
    await walk(d, 0);
  } catch (_) {}
  return (n, (bytes / (1024 * 1024)).round());
}
