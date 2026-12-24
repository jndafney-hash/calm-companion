import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Build 8: pick a folder without typing. Big rows that a controller,
/// touch or mouse can drive: places (drives, home, SD cards), ROM folders
/// found by themselves, then tap into folders and "Use this folder".
Future<String?> pickFolder(BuildContext context) =>
    Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => const FolderPicker()));

const _storage = MethodChannel('cc/storage');

/// Android: "All files access" lets cc read ROM folders.
Future<bool> hasFileAccess() async {
  if (!Platform.isAndroid) return true;
  try {
    return await _storage.invokeMethod<bool>('hasAccess') ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

Future<void> askFileAccess() async {
  try {
    await _storage.invokeMethod<void>('askAccess');
  } on PlatformException {
    // Nothing to do: the settings page didn't open.
  } on MissingPluginException {
    // Not on Android.
  }
}

/// Android: phone storage and SD cards as Android reports them (build 10).
Future<List<(String, String, IconData)>> androidVolumes() async {
  if (!Platform.isAndroid) return const [];
  try {
    final l = await _storage.invokeListMethod<Map<Object?, Object?>>('volumes');
    return [
      for (final v in l ?? const <Map<Object?, Object?>>[])
        if (v['path'] case final String p)
          (
            (v['removable'] == true ? 'SD card · ' : '') +
                ((v['name'] as String?) ?? p.split('/').last),
            p,
            v['removable'] == true
                ? Icons.sd_card_rounded
                : Icons.smartphone_rounded,
          ),
    ];
  } on PlatformException {
    return const [];
  } on MissingPluginException {
    return const [];
  }
}

/// Where to start: drives, home, SD cards.
List<(String, String, IconData)> folderPlaces() {
  final out = <(String, String, IconData)>[];
  void add(String label, String path, IconData icon) {
    if (out.any((p) => p.$2 == path)) return;
    try {
      if (Directory(path).existsSync()) out.add((label, path, icon));
    } on FileSystemException {
      // Unreadable: leave it out.
    }
  }

  final home =
      Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? '';
  if (Platform.isWindows) {
    for (var c = 'C'.codeUnitAt(0); c <= 'Z'.codeUnitAt(0); c++) {
      final d = '${String.fromCharCode(c)}:\\';
      add('Drive ${String.fromCharCode(c)}:', d, Icons.storage_rounded);
    }
    if (home.isNotEmpty) add('Home', home, Icons.home_rounded);
  } else if (Platform.isAndroid) {
    add('Phone storage', '/storage/emulated/0', Icons.smartphone_rounded);
    try {
      for (final e in Directory('/storage').listSync()) {
        final n = e.path.split('/').last;
        if (e is Directory && n != 'emulated' && n != 'self') {
          add('SD card $n', e.path, Icons.sd_card_rounded);
        }
      }
    } on FileSystemException {
      // No access yet.
    }
  } else {
    if (home.isNotEmpty) add('Home', home, Icons.home_rounded);
    for (final root in ['/run/media', '/media', '/mnt']) {
      try {
        for (final e in Directory(root).listSync()) {
          if (e is! Directory) continue;
          // /run/media/<user>/<card> or /media/<card>
          final inner = e.listSync().whereType<Directory>().toList();
          if (root == '/run/media') {
            for (final c in inner) {
              add(
                'SD card ${c.path.split('/').last}',
                c.path,
                Icons.sd_card_rounded,
              );
            }
          } else {
            add(e.path.split('/').last, e.path, Icons.sd_card_rounded);
          }
        }
      } on FileSystemException {
        // Not there.
      }
    }
  }
  return out;
}

/// ROM folders in the usual spots (Emulation/roms, ROMs, RetroPie…).
List<String> foundRomFolders([List<(String, String, IconData)>? places]) {
  const names = [
    'ROMs',
    'roms',
    'Roms',
    'Emulation/roms',
    'Emulation/ROMs',
    'RetroPie/roms',
    'Games/ROMs',
    'RetroArch/roms',
    'Emulation',
  ];
  final out = <String>[];
  final sep = Platform.pathSeparator;
  for (final p in places ?? folderPlaces()) {
    for (final n in names) {
      final path = p.$2.endsWith(sep)
          ? '${p.$2}${n.replaceAll('/', sep)}'
          : '${p.$2}$sep${n.replaceAll('/', sep)}';
      try {
        if (Directory(path).existsSync() && !out.contains(path)) {
          // "Emulation" alone only if it has no roms folder inside.
          if (n == 'Emulation' && out.any((o) => o.startsWith('$path$sep'))) {
            continue;
          }
          out.add(path);
        }
      } on FileSystemException {
        // Skip.
      }
    }
  }
  return out;
}

class FolderPicker extends StatefulWidget {
  const FolderPicker({super.key});

  @override
  State<FolderPicker> createState() => _FolderPickerState();
}

class _FolderPickerState extends State<FolderPicker> {
  String? _at;
  bool _access = true;
  late List<(String, String, IconData)> _places = folderPlaces();
  late List<String> _found = foundRomFolders(_places);

  @override
  void initState() {
    super.initState();
    hasFileAccess().then((v) {
      if (mounted) setState(() => _access = v);
    });
    _addVolumes();
  }

  /// Tests: start inside [path].
  @visibleForTesting
  void debugOpen(String path) => _at = path;

  void _reload() {
    setState(() {
      _places = folderPlaces();
      _found = foundRomFolders(_places);
    });
    _addVolumes();
  }

  // Build 10: Android's own list finds SD cards /storage can't show.
  Future<void> _addVolumes() async {
    final v = await androidVolumes();
    if (!mounted || v.isEmpty) return;
    setState(() {
      _places = [
        ...v,
        for (final p in _places)
          if (!v.any((x) => x.$2 == p.$2)) p,
      ];
      _found = foundRomFolders(_places);
    });
  }

  List<Directory> _children(String path) {
    try {
      final l =
          Directory(path)
              .listSync(followLinks: false)
              .whereType<Directory>()
              .where(
                (d) =>
                    !d.path.split(Platform.pathSeparator).last.startsWith('.'),
              )
              .toList()
            ..sort(
              (a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()),
            );
      return l;
    } on FileSystemException {
      return const [];
    }
  }

  String _name(String path) {
    final parts = path.split(Platform.pathSeparator).where((s) => s.isNotEmpty);
    return parts.isEmpty ? path : parts.last;
  }

  String? _up(String path) {
    final parent = Directory(path).parent.path;
    return parent == path ? null : parent;
  }

  Widget _row(
    String title,
    IconData icon,
    VoidCallback onTap, {
    String? sub,
    Key? key,
    bool use = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Material(
      color: use
          ? const Color(0xFF6C5CE7).withValues(alpha: 0.25)
          : Colors.white.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(16),
      child: ListTile(
        key: key,
        minTileHeight: 60,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        leading: Icon(icon, size: 28),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        subtitle: sub == null
            ? null
            : Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: use
            ? const Icon(Icons.check_circle_rounded)
            : const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final at = _at;
    final kids = at == null ? const <Directory>[] : _children(at);
    return PopScope(
      canPop: at == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) setState(() => _at = _up(at!) == null ? null : _up(at));
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(at == null ? 'Pick a ROM folder' : _name(at)),
        ),
        body: ListView(
          key: const ValueKey('folder-picker'),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            if (!_access)
              _row(
                'Allow access to files',
                Icons.lock_open_rounded,
                () async {
                  await askFileAccess();
                  final v = await hasFileAccess();
                  if (mounted) {
                    setState(() => _access = v);
                    _reload();
                  }
                },
                sub: 'Android asks once: turn on "All files access" for cc',
                key: const ValueKey('folder-access'),
                use: true,
              ),
            if (at == null) ...[
              if (_found.isNotEmpty) ...[
                const _Label('FOUND ON THIS DEVICE'),
                for (final f in _found)
                  _row(
                    _name(f),
                    Icons.videogame_asset_rounded,
                    () => Navigator.pop(context, f),
                    sub: f,
                    key: ValueKey('folder-found-$f'),
                    use: true,
                  ),
              ],
              const _Label('BROWSE'),
              for (final p in _places)
                _row(
                  p.$1,
                  p.$3,
                  () => setState(() => _at = p.$2),
                  sub: p.$2,
                  key: ValueKey('folder-place-${p.$2}'),
                ),
              if (_places.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text('No folders can be read yet.'),
                ),
            ] else ...[
              _row(
                'Use this folder',
                Icons.check_rounded,
                () => Navigator.pop(context, at),
                sub: at,
                key: const ValueKey('folder-use'),
                use: true,
              ),
              _row(
                'Up',
                Icons.arrow_upward_rounded,
                () => setState(() => _at = _up(at)),
                key: const ValueKey('folder-up'),
              ),
              for (final d in kids)
                _row(
                  _name(d.path),
                  Icons.folder_rounded,
                  () => setState(() => _at = d.path),
                  key: ValueKey('folder-${_name(d.path)}'),
                ),
              if (kids.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text('No folders inside.'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.3,
        color: Theme.of(context).colorScheme.outline,
      ),
    ),
  );
}
