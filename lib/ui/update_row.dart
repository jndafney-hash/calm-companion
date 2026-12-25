import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../collect/updater.dart';
import '../core/update.dart';

/// Build 9: your build and a big "Check for updates" button. cc only goes
/// online when you press it (to GitHub, for its own new build).
class UpdateRow extends StatefulWidget {
  const UpdateRow({super.key, required this.appBuild, this.checker});
  final int appBuild;

  /// Tests replace the online check.
  final Future<UpdateInfo?> Function()? checker;

  @override
  State<UpdateRow> createState() => _UpdateRowState();
}

class _UpdateRowState extends State<UpdateRow> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  String _say = '';
  UpdateInfo? _offer;
  double? _progress;
  bool _busy = false;

  Future<void> _check() async {
    setState(() {
      _busy = true;
      _say = 'Checking…';
    });
    final u = await (widget.checker ?? Updater.check)();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _offer = u != null && u.build > widget.appBuild ? u : null;
      _say = u == null
          ? 'Couldn\'t check. Is this device online?'
          : _offer != null
          ? 'Build ${u.build} is ready'
          : 'You have the newest build';
    });
  }

  Future<void> _update() async {
    final u = _offer!;
    setState(() {
      _busy = true;
      _progress = 0;
      _say = 'Downloading build ${u.build}…';
    });
    final f = await Updater.download(u, (p) {
      if (mounted) setState(() => _progress = p);
    });
    if (!mounted) return;
    if (f == null) {
      setState(() {
        _busy = false;
        _progress = null;
        _say = 'The download didn\'t finish or didn\'t match. Try again.';
      });
      return;
    }
    setState(() => _say = 'Installing… cc restarts by itself');
    await _install(f);
  }

  /// Build 13: an update waiting for Android's "Allow from this source".
  File? _waiting;

  Future<void> _install(File f) async {
    final err = await Updater.install(f);
    if (!mounted) return;
    if (err == Updater.needsAllow) {
      _waiting = f;
      setState(() {
        _busy = false;
        _progress = null;
        _say =
            'Turn on "Allow from this source" for Calm Companion, then come '
            'back: the update installs by itself.';
      });
      return;
    }
    _waiting = null;
    setState(() {
      _busy = false;
      _progress = null;
      _say =
          err ??
          (Platform.isAndroid
              ? 'Tap Update in Android\'s installer, then Open'
              : 'Installing…');
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from Android's settings page: try the waiting update again.
    final f = _waiting;
    if (state == AppLifecycleState.resumed && f != null && !_busy) {
      setState(() {
        _busy = true;
        _say = 'Installing…';
      });
      _install(f);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Text(
          widget.appBuild == 0
              ? 'Calm Companion'
              : 'Calm Companion · build ${widget.appBuild}',
          style: TextStyle(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        if (_offer == null)
          OutlinedButton.icon(
            key: const ValueKey('update-check'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(220, 52)),
            onPressed: _busy ? null : _check,
            icon: const Icon(Icons.system_update_alt_rounded),
            label: const Text('Check for updates'),
          )
        else
          FilledButton.icon(
            key: const ValueKey('update-install'),
            style: FilledButton.styleFrom(minimumSize: const Size(220, 52)),
            onPressed: _busy ? null : _update,
            icon: const Icon(Icons.download_rounded),
            label: Text('Update to build ${_offer!.build}'),
          ),
        if (_progress != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(40, 8, 40, 0),
            child: LinearProgressIndicator(value: _progress),
          ),
        if (_say.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              _say,
              key: const ValueKey('update-status'),
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }
}
