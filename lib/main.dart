import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'core/settings.dart';
import 'state.dart';
import 'ui/home.dart';
import 'ui/pad_navigation.dart';

/// Set by CI: `--dart-define=APP_BUILD=<run number>`.
const appBuild = int.fromEnvironment('APP_BUILD');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = await getApplicationSupportDirectory();
  final file = File('${dir.path}${Platform.pathSeparator}companion.json');
  final settings = await CompanionSettings.load(
    file,
    defaultName: Platform.localHostname,
  );
  final state = CompanionState(settings, file, appBuild: appBuild);
  await state.start();
  runApp(CompanionApp(state: state));
}

class CompanionApp extends StatelessWidget {
  const CompanionApp({super.key, required this.state});
  final CompanionState state;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Calm Companion',
    debugShowCheckedModeBanner: false,
    theme: ccTheme(Brightness.light),
    darkTheme: ccTheme(Brightness.dark),
    builder: (context, child) => PadNavigation(child: child!),
    home: HomeScreen(state: state, appBuild: appBuild),
  );
}

/// Big, easy targets for touch on a handheld and for a controller in Xbox
/// mode (build 5): buttons at least 52 px tall, rows 60 px.
ThemeData ccTheme(Brightness b) {
  const big = Size(64, 52);
  final shape = WidgetStatePropertyAll<OutlinedBorder>(
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  );
  const pad = WidgetStatePropertyAll(
    EdgeInsets.symmetric(horizontal: 22, vertical: 12),
  );
  const text = WidgetStatePropertyAll(
    TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
  );
  return ThemeData(
    colorSchemeSeed: const Color(0xFF6C5CE7),
    brightness: b,
    useMaterial3: true,
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(big),
        padding: pad,
        shape: shape,
        textStyle: text,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(big),
        padding: pad,
        shape: shape,
        textStyle: text,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(56, 48)),
        padding: pad,
        shape: shape,
        textStyle: text,
      ),
    ),
    iconButtonTheme: const IconButtonThemeData(
      style: ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(52, 52)),
        iconSize: WidgetStatePropertyAll(26),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      minTileHeight: 60,
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    ),
  );
}
