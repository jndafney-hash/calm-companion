import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../core/print_helper.dart';

/// Build 16: opens models in Bambu Studio and design links in the browser
/// on this PC, for Calm Tasks' 3D printing page.
class PrintTools {
  /// Where Bambu Studio is, or null.
  static String? studio() => firstExisting(
    studioPaths(windows: Platform.isWindows, env: Platform.environment),
    (p) => p.isNotEmpty && File(p).existsSync(),
  );

  static Map<String, Object?> info() => {
    'studio': studio() != null,
    'canOpenLinks': Platform.isWindows || Platform.isLinux,
  };

  /// "Calm Prints" in the user's Documents.
  static Future<Directory> folder() async {
    Directory base;
    try {
      base = await getApplicationDocumentsDirectory();
    } on Object {
      base = Directory.systemTemp;
    }
    final d = Directory('${base.path}${Platform.pathSeparator}Calm Prints');
    await d.create(recursive: true);
    return d;
  }

  /// Saves [bytes] as [name] (a [modelFileName]) and opens it in Bambu
  /// Studio. Returns an error to show, or null.
  static Future<String?> openModel(String name, List<int> bytes) async {
    final exe = studio();
    final d = await folder();
    var path = '${d.path}${Platform.pathSeparator}$name';
    if (File(path).existsSync()) {
      final dot = name.lastIndexOf('.');
      final stamp = DateTime.now().millisecondsSinceEpoch;
      path =
          '${d.path}${Platform.pathSeparator}'
          '${name.substring(0, dot)} $stamp${name.substring(dot)}';
    }
    await File(path).writeAsBytes(bytes, flush: true);
    if (exe == null) {
      return 'Saved in Calm Prints. Bambu Studio isn’t installed here.';
    }
    try {
      // Arguments go straight to the program (no shell).
      await Process.start(exe, [path], mode: ProcessStartMode.detached);
      return null;
    } on Object {
      return 'Saved in Calm Prints, but Bambu Studio didn’t open.';
    }
  }

  /// Opens a [designUrl] in the default browser.
  static Future<bool> openLink(Uri url) async {
    try {
      if (Platform.isWindows) {
        // No shell: rundll32 hands the URL to the default browser.
        await Process.start('rundll32', [
          'url.dll,FileProtocolHandler',
          url.toString(),
        ], mode: ProcessStartMode.detached);
        return true;
      }
      if (Platform.isLinux) {
        await Process.start('xdg-open', [
          url.toString(),
        ], mode: ProcessStartMode.detached);
        return true;
      }
    } on Object {
      return false;
    }
    return false;
  }
}
