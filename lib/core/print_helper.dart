/// Build 16: the PC side of Calm Tasks' 3D printing page. Pure rules
/// here; launching lives in `collect/print_tools.dart`.
///
/// - A model file from the phone is saved under "Calm Prints" and opened
///   in Bambu Studio, where you pick the printer and press Print.
/// - A design link opens in this PC's browser (MakerWorld / Printables
///   only), so "Open in Bambu Studio" there works with your own sign-in.
/// - Nothing is sent to a printer from here, and nothing goes to the
///   internet from cc itself.
library;

/// Model files Bambu Studio opens.
const modelExtensions = ['stl', '3mf', 'obj', 'step', 'stp'];

/// The biggest file the phone may send.
const maxModelBytes = 80 * 1024 * 1024;

/// Hosts a link may open in the PC's browser.
const designHosts = [
  'makerworld.com',
  'www.makerworld.com',
  'printables.com',
  'www.printables.com',
];

/// The link, if it's an https page on [designHosts] (no user info, no odd
/// port, nothing a shell could misread).
Uri? designUrl(String raw) {
  final s = raw.trim();
  if (s.length > 600 || RegExp(r'''[\s"'`<>^|&%]''').hasMatch(s)) {
    return null;
  }
  final u = Uri.tryParse(s);
  if (u == null ||
      u.scheme != 'https' ||
      u.userInfo.isNotEmpty ||
      u.hasPort ||
      !designHosts.contains(u.host.toLowerCase())) {
    return null;
  }
  return u;
}

/// A safe file name for a model: letters, digits, space, - _ . only, its
/// extension one of [modelExtensions]. null if it isn't a model.
String? modelFileName(String raw) {
  final base = raw.split(RegExp(r'[\\/]')).last.trim();
  final dot = base.lastIndexOf('.');
  if (dot <= 0) return null;
  final ext = base.substring(dot + 1).toLowerCase();
  if (!modelExtensions.contains(ext)) return null;
  var stem = base
      .substring(0, dot)
      .replaceAll(RegExp(r'[^A-Za-z0-9 _.-]'), '_')
      .replaceAll(RegExp(r'\.{2,}'), '_')
      .trim();
  if (stem.isEmpty) stem = 'model';
  if (stem.length > 80) stem = stem.substring(0, 80);
  return '$stem.$ext';
}

/// The first few bytes look like that kind of model (so a renamed file of
/// another kind isn't opened).
bool looksLikeModel(String name, List<int> head) {
  final ext = name.split('.').last.toLowerCase();
  bool starts(String s) =>
      head.length >= s.length && String.fromCharCodes(head.take(s.length)) == s;
  return switch (ext) {
    // 3MF is a zip.
    '3mf' => starts('PK'),
    // Binary STL has an 80-byte header (anything) + count; ASCII says solid.
    'stl' => head.length >= 84 || starts('solid'),
    'obj' => head.isNotEmpty && !starts('PK') && !starts('MZ'),
    'step' || 'stp' => starts('ISO-10303-21'),
    _ => false,
  };
}

/// Where a tool lives, from the paths that exist (first wins).
String? firstExisting(List<String> paths, bool Function(String) exists) {
  for (final p in paths) {
    if (exists(p)) return p;
  }
  return null;
}

/// Bambu Studio's usual places.
List<String> studioPaths({
  required bool windows,
  Map<String, String> env = const {},
}) => windows
    ? [
        '${env['ProgramFiles'] ?? r'C:\Program Files'}\\Bambu Studio\\bambu-studio.exe',
        '${env['LOCALAPPDATA'] ?? ''}\\Programs\\Bambu Studio\\bambu-studio.exe',
      ]
    : [
        '/usr/bin/bambu-studio',
        '/usr/local/bin/bambu-studio',
        '${env['HOME'] ?? ''}/Applications/BambuStudio.AppImage',
        '/var/lib/flatpak/exports/bin/com.bambulab.BambuStudio',
        '${env['HOME'] ?? ''}/.local/share/flatpak/exports/bin/com.bambulab.BambuStudio',
      ];
