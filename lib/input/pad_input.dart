import 'dart:async';

import 'package:flutter/services.dart';
import 'package:gamepads/gamepads.dart';

/// What a game controller does in cc (build 5).
enum PadCommand { up, down, left, right, activate, back }

/// Controller bindings, in one place.
///
/// | Input               | Does                       |
/// |---------------------|----------------------------|
/// | D-pad, left stick   | move between items         |
/// | A                   | press (like Enter)         |
/// | B                   | back / close (like Esc)    |
abstract final class PadInput {
  static PadCommand? forButton(GamepadButton b) => switch (b) {
    GamepadButton.dpadUp => PadCommand.up,
    GamepadButton.dpadDown => PadCommand.down,
    GamepadButton.dpadLeft => PadCommand.left,
    GamepadButton.dpadRight => PadCommand.right,
    GamepadButton.a => PadCommand.activate,
    GamepadButton.b => PadCommand.back,
    _ => null,
  };

  /// Left stick as a D-pad. [value] is -1..1 (Y: 1 = up).
  static PadCommand? forStick(GamepadAxis axis, double value) => switch (axis) {
    GamepadAxis.leftStickX => value > 0 ? PadCommand.right : PadCommand.left,
    GamepadAxis.leftStickY => value > 0 ? PadCommand.up : PadCommand.down,
    _ => null,
  };

  static bool repeats(PadCommand c) =>
      c == PadCommand.up ||
      c == PadCommand.down ||
      c == PadCommand.left ||
      c == PadCommand.right;

  static (PhysicalKeyboardKey, LogicalKeyboardKey) keyFor(
    PadCommand c,
  ) => switch (c) {
    PadCommand.up => (PhysicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowUp),
    PadCommand.down => (
      PhysicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
    ),
    PadCommand.left => (
      PhysicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowLeft,
    ),
    PadCommand.right => (
      PhysicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowRight,
    ),
    PadCommand.activate => (
      PhysicalKeyboardKey.enter,
      LogicalKeyboardKey.enter,
    ),
    PadCommand.back => (PhysicalKeyboardKey.escape, LogicalKeyboardKey.escape),
  };

  /// Presses with hold-to-repeat for moves (first repeat 400 ms, then every
  /// 110 ms). Sticks count past 0.6 and let go under 0.3, so drift never
  /// moves anything.
  static Stream<PadCommand> fromEvents(Stream<NormalizedGamepadEvent> events) {
    const firstRepeat = Duration(milliseconds: 400);
    const every = Duration(milliseconds: 110);
    final held = <Object, (PadCommand, Object?)>{};
    late StreamController<PadCommand> out;

    void release(Object id) {
      final t = held.remove(id)?.$2;
      if (t is Timer) t.cancel();
    }

    void press(Object id, PadCommand c) {
      if (held.containsKey(id)) return;
      out.add(c);
      Timer? timer;
      if (repeats(c)) {
        timer = Timer(firstRepeat, () {
          var n = 0;
          held[id] = (
            c,
            Timer.periodic(every, (t) {
              if (++n > 60) return t.cancel();
              out.add(c);
            }),
          );
        });
      }
      held[id] = (c, timer);
    }

    StreamSubscription<NormalizedGamepadEvent>? sub;
    out = StreamController<PadCommand>(
      onListen: () {
        sub = events.listen((e) {
          final b = e.button;
          final a = e.axis;
          if (b != null) {
            final c = forButton(b);
            if (c == null) return;
            final id = (e.gamepadId, b);
            e.value >= 0.5 ? press(id, c) : release(id);
          } else if (a != null) {
            final c = forStick(a, e.value);
            if (c == null) return;
            final id = (e.gamepadId, a);
            if (e.value.abs() >= 0.6) {
              if (held[id] != null && held[id]!.$1 != c) release(id);
              press(id, c);
            } else if (e.value.abs() < 0.3) {
              release(id);
            }
          }
        }, onError: (Object _) {});
      },
      onCancel: () {
        for (final id in held.keys.toList()) {
          release(id);
        }
        return sub?.cancel();
      },
    );
    return out.stream;
  }

  /// The real controller; empty where the plugin isn't available.
  static Stream<PadCommand> controller() {
    try {
      return fromEvents(Gamepads.normalizedEvents);
    } on Object {
      return const Stream.empty();
    }
  }
}
