import 'dart:io';

import 'package:calm_companion/ui/folder_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('finds ROM folders in the usual spots', () {
    final root = Directory.systemTemp.createTempSync('cc_roms');
    addTearDown(() => root.deleteSync(recursive: true));
    Directory('${root.path}/Emulation/roms/snes').createSync(recursive: true);
    Directory('${root.path}/ROMs').createSync();
    final found = foundRomFolders([('Card', root.path, Icons.sd_card)]);
    expect(found, contains('${root.path}/ROMs'));
    expect(found, contains('${root.path}/Emulation/roms'));
    expect(found, isNot(contains('${root.path}/Emulation')));
  });

  testWidgets('browse into a folder and use it, no typing', (tester) async {
    final root = Directory.systemTemp.createTempSync('cc_pick');
    addTearDown(() => root.deleteSync(recursive: true));
    Directory('${root.path}/Games').createSync();
    String? got;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => got = await pickFolder(context),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('folder-picker')), findsOneWidget);
    // Home is a place on Linux; walk from there isn't needed: open the
    // temp folder's parent through Up from a place we know exists.
    final state = tester.state(find.byType(FolderPicker));
    // ignore: invalid_use_of_protected_member
    state.setState(() => (state as dynamic).debugOpen(root.path));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('folder-Games')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('folder-use')));
    await tester.pumpAndSettle();
    expect(got, '${root.path}/Games');
  });
}
