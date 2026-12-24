import 'dart:convert';

import 'package:calm_companion/core/update.dart';
import 'package:calm_companion/ui/update_row.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('SHA-256 matches known answers', () {
    expect(
      sha256Hex(utf8.encode('')),
      'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
    );
    expect(
      sha256Hex(utf8.encode('abc')),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
    expect(
      sha256Hex(utf8.encode('a' * 1000)),
      '41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3',
    );
  });

  test('version.json: only GitHub links with a checksum', () {
    final sum = 'a' * 64;
    final ok = {
      'build': 9,
      'windows': 'https://github.com/x/y/releases/download/latest/a.zip',
      'windowsSha256': sum,
      'apk': 'https://evil.example/a.apk',
      'apkSha256': sum,
    };
    expect(parseVersion(ok, 'windows')!.build, 9);
    expect(parseVersion(ok, 'android'), isNull);
    expect(parseVersion(ok, 'linux'), isNull);
    expect(parseVersion({'build': 'x'}, 'windows'), isNull);
  });

  testWidgets('check shows the new build and the update button', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UpdateRow(
            appBuild: 8,
            checker: () async =>
                const UpdateInfo(9, 'https://github.com/x', ''),
          ),
        ),
      ),
    );
    await t.tap(find.byKey(const ValueKey('update-check')));
    await t.pumpAndSettle();
    expect(find.text('Build 9 is ready'), findsOneWidget);
    expect(find.byKey(const ValueKey('update-install')), findsOneWidget);
  });
}
