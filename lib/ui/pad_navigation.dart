import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../input/pad_input.dart';

/// Lets a game controller drive cc (build 5): D-pad / left stick move,
/// A presses, B goes back. Works by sending the matching keyboard keys
/// through Flutter, so every button, switch, list and dialog acts as it
/// does with a keyboard. Up/down go in reading order and scroll the page so
/// the selected item is always in view. A bold glowing outline shows what
/// is selected; touching the screen hides it again.
///
/// In Xbox mode / Steam Input the controller may already arrive as keys:
/// a key that just came from both is only acted on once.
class PadNavigation extends StatefulWidget {
  const PadNavigation({super.key, required this.child, this.commands});
  final Widget child;

  /// Where commands come from; the real controller unless a test says so.
  final Stream<PadCommand>? commands;

  @override
  State<PadNavigation> createState() => _PadNavigationState();
}

class _PadNavigationState extends State<PadNavigation> {
  StreamSubscription<PadCommand>? _sub;
  final _clock = Stopwatch()..start();
  static const _same = Duration(milliseconds: 350);
  final _fromPad = <LogicalKeyboardKey, Duration>{};
  final _typed = <LogicalKeyboardKey, Duration>{};
  Rect? _ring;

  @override
  void initState() {
    super.initState();
    _sub = (widget.commands ?? PadInput.controller()).listen(_onCommand);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    FocusManager.instance.addListener(_soon);
    FocusManager.instance.addHighlightModeListener(_onMode);
  }

  @override
  void dispose() {
    _sub?.cancel();
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    FocusManager.instance.removeListener(_soon);
    FocusManager.instance.removeHighlightModeListener(_onMode);
    super.dispose();
  }

  void _onPointer(PointerEvent e) {
    if (e is PointerDownEvent) {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic;
    }
  }

  void _onMode(FocusHighlightMode _) => _soon();

  void _highlight() => FocusManager.instance.highlightStrategy =
      FocusHighlightStrategy.alwaysTraditional;

  bool _focusFirstIfNone() {
    final f = FocusManager.instance.primaryFocus;
    if (f != null && f is! FocusScopeNode) return false;
    (f ?? FocusManager.instance.rootScope).nextFocus();
    return true;
  }

  void _move(bool down) {
    _highlight();
    if (_focusFirstIfNone()) return _reveal();
    final f = FocusManager.instance.primaryFocus!;
    final ctx = f.context;
    if (ctx == null) return;
    final policy =
        FocusTraversalGroup.maybeOf(ctx) ?? ReadingOrderTraversalPolicy();
    final atEdge = down
        ? policy.findLastFocus(f, ignoreCurrentFocus: true) == f
        : policy.findFirstFocus(f, ignoreCurrentFocus: true) == f;
    if (atEdge && _scrollMore(ctx, down)) return;
    down ? f.nextFocus() : f.previousFocus();
    _reveal();
  }

  bool _scrollMore(BuildContext ctx, bool down) {
    final p = Scrollable.maybeOf(ctx)?.position;
    if (p == null) return false;
    final to = (p.pixels + (down ? 1 : -1) * p.viewportDimension * 0.8).clamp(
      p.minScrollExtent,
      p.maxScrollExtent,
    );
    if ((to - p.pixels).abs() < 1) return false;
    p.animateTo(
      to,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
    return true;
  }

  /// Keeps the selected item on screen.
  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final c = FocusManager.instance.primaryFocus?.context;
    if (c == null || !c.mounted) return;
    Scrollable.ensureVisible(
      c,
      alignment: 0.5,
      alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  });

  void _onCommand(PadCommand c) {
    final key = PadInput.keyFor(c);
    final now = _clock.elapsed;
    final typed = _typed[key.$2];
    if (typed != null && now - typed < _same) return;
    _fromPad[key.$2] = now;
    if (c == PadCommand.up || c == PadCommand.down) {
      return _move(c == PadCommand.down);
    }
    _highlight();
    if (PadInput.repeats(c) && _focusFirstIfNone()) return _reveal();
    if (c == PadCommand.back && _popRoute()) return;
    _tap(key.$1, key.$2);
  }

  /// B with nothing to close inside the page: back out of a dialog/sheet.
  bool _popRoute() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    final nav = Navigator.maybeOf(ctx);
    if (nav == null || !nav.canPop()) return false;
    nav.maybePop();
    return true;
  }

  KeyEventResult _onRealKey(FocusNode node, KeyEvent e) {
    if (e.synthesized || e is KeyUpEvent) return KeyEventResult.ignored;
    final now = _clock.elapsed;
    final pad = _fromPad[e.logicalKey];
    if (pad != null && now - pad < _same) return KeyEventResult.handled;
    _typed[e.logicalKey] = now;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) {
      _move(k == LogicalKeyboardKey.arrowDown);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _tap(PhysicalKeyboardKey physical, LogicalKeyboardKey logical) {
    // ignore: deprecated_member_use
    final m = ServicesBinding.instance.keyEventManager;
    for (final t in [ui.KeyEventType.down, ui.KeyEventType.up]) {
      // ignore: deprecated_member_use
      m.handleKeyData(
        ui.KeyData(
          timeStamp: _clock.elapsed,
          type: t,
          physical: physical.usbHidUsage,
          logical: logical.keyId,
          character: null,
          synthesized: true,
        ),
      );
    }
  }

  void _soon() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());

  void _measure() {
    if (!mounted) return;
    final f = FocusManager.instance.primaryFocus;
    Rect? r;
    if (FocusManager.instance.highlightMode == FocusHighlightMode.traditional &&
        f != null &&
        f is! FocusScopeNode &&
        f.context != null &&
        f.context!.findRenderObject()?.attached == true) {
      r = f.rect;
      final screen = MediaQuery.sizeOf(context);
      if (r.width > screen.width * 0.9 && r.height > screen.height * 0.9) {
        r = null;
      }
    }
    if (r != _ring) setState(() => _ring = r);
  }

  @override
  Widget build(BuildContext context) {
    final ring = _ring;
    final c = Theme.of(context).colorScheme.primary;
    return NotificationListener<ScrollNotification>(
      onNotification: (_) {
        _soon();
        return false;
      },
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _onRealKey,
        child: Stack(
          children: [
            widget.child,
            if (ring != null)
              Positioned.fromRect(
                rect: ring.inflate(5),
                child: IgnorePointer(
                  child: DecoratedBox(
                    key: const ValueKey('pad-ring'),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: c, width: 3.5),
                      boxShadow: [
                        BoxShadow(
                          color: c.withValues(alpha: 0.45),
                          blurRadius: 14,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
