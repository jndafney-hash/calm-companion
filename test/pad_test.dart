import 'dart:async';

import 'package:calm_companion/input/pad_input.dart';
import 'package:calm_companion/main.dart';
import 'package:calm_companion/ui/pad_navigation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepads/gamepads.dart';
import 'package:material_ui/material_ui.dart';

final _raw = GamepadEvent(
  gamepadId: '1',
  timestamp: 0,
  type: KeyType.button,
  key: 'x',
  value: 0,
);

NormalizedGamepadEvent _b(GamepadButton b, double v) => NormalizedGamepadEvent(
  gamepadId: '1',
  timestamp: 0,
  button: b,
  rawEvent: _raw,
  value: v,
);

NormalizedGamepadEvent _a(GamepadAxis a, double v) => NormalizedGamepadEvent(
  gamepadId: '1',
  timestamp: 0,
  axis: a,
  value: v,
  rawEvent: _raw,
);

void main() {
  test('buttons press once; a drifting stick never moves', () async {
    final src = StreamController<NormalizedGamepadEvent>();
    final got = <PadCommand>[];
    final sub = PadInput.fromEvents(src.stream).listen(got.add);
    src
      ..add(_b(GamepadButton.a, 1))
      ..add(_b(GamepadButton.a, 1))
      ..add(_b(GamepadButton.a, 0))
      ..add(_a(GamepadAxis.leftStickY, 0.4))
      ..add(_a(GamepadAxis.leftStickY, -0.9))
      ..add(_a(GamepadAxis.leftStickY, 0.1))
      ..add(_b(GamepadButton.b, 1))
      ..add(_b(GamepadButton.rightTrigger, 1));
    await Future<void>.delayed(Duration.zero);
    expect(got, [PadCommand.activate, PadCommand.down, PadCommand.back]);
    await sub.cancel();
  });

  testWidgets('controller moves between buttons and presses them', (
    tester,
  ) async {
    final pad = StreamController<PadCommand>();
    var pressed = '';
    await tester.pumpWidget(
      MaterialApp(
        theme: ccTheme(Brightness.light),
        builder: (_, c) => PadNavigation(commands: pad.stream, child: c!),
        home: Scaffold(
          body: Column(
            children: [
              FilledButton(
                onPressed: () => pressed = 'one',
                child: const Text('One'),
              ),
              FilledButton(
                onPressed: () => pressed = 'two',
                child: const Text('Two'),
              ),
            ],
          ),
        ),
      ),
    );
    pad.add(PadCommand.down);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pad-ring')), findsOneWidget);
    pad.add(PadCommand.down);
    await tester.pumpAndSettle();
    pad.add(PadCommand.activate);
    await tester.pumpAndSettle();
    expect(pressed, 'two');
    // Touch hides the outline again.
    await tester.tap(find.text('One'));
    await tester.pumpAndSettle();
    expect(pressed, 'one');
    expect(find.byKey(const ValueKey('pad-ring')), findsNothing);
    expect(
      tester.getSize(find.byType(FilledButton).first).height,
      greaterThanOrEqualTo(52),
    );
  });
}
