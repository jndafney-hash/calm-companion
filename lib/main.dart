import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'core/settings.dart';
import 'state.dart';
import 'ui/home.dart';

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
  final state = CompanionState(settings, file);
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
    theme: ThemeData(
      colorSchemeSeed: const Color(0xFF6C5CE7),
      useMaterial3: true,
    ),
    darkTheme: ThemeData(
      colorSchemeSeed: const Color(0xFF6C5CE7),
      brightness: Brightness.dark,
      useMaterial3: true,
    ),
    home: HomeScreen(state: state, appBuild: appBuild),
  );
}
