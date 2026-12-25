import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'folder_picker.dart';
import 'update_row.dart';

import 'package:qr_flutter/qr_flutter.dart';

import '../core/report.dart';
import '../core/trust.dart';
import '../state.dart';

/// One screen: who this device is, the pairing QR, what it sends.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.state, this.appBuild = 0});
  final CompanionState state;
  final int appBuild;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) {
      final scheme = Theme.of(context).colorScheme;
      final r = state.lastReport;
      final pair = state.pairing;
      return Scaffold(
        backgroundColor: Color.alphaBlend(
          scheme.primary.withValues(alpha: 0.06),
          scheme.surface,
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _Header(state: state, report: r),
                  const SizedBox(height: 12),
                  _Card(
                    title: 'Pair with Calm Tasks',
                    child: pair == null
                        ? const Text(
                            'Not on a Wi-Fi network yet. Connect to the same '
                            'Wi-Fi as your phone, then tap Refresh.',
                          )
                        : Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: QrImageView(
                                  key: const ValueKey('pair-qr'),
                                  data: pair.toUri().toString(),
                                  size: 200,
                                ),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'In Calm Tasks: Gaming › your device › '
                                'Connect, then scan this.',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${pair.host}:${pair.port}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: scheme.primary,
                                ),
                              ),
                              TextButton.icon(
                                icon: const Icon(Icons.copy_rounded, size: 18),
                                label: const Text('Copy pairing link'),
                                onPressed: () => Clipboard.setData(
                                  ClipboardData(text: pair.toUri().toString()),
                                ),
                              ),
                              if (state.lastAsked != null)
                                Text(
                                  'Calm Tasks last checked in at '
                                  '${TimeOfDay.fromDateTime(state.lastAsked!).format(context)}',
                                  style: TextStyle(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                  ),
                  _Card(
                    title: 'What it sends',
                    action: state.refreshing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : IconButton(
                            key: const ValueKey('refresh'),
                            tooltip: 'Refresh',
                            icon: const Icon(Icons.refresh_rounded),
                            onPressed: state.refresh,
                          ),
                    child: r == null
                        ? const Text('Reading this device…')
                        : _ReportView(r),
                  ),
                  _Card(
                    title: 'ROM folders',
                    action: IconButton(
                      key: const ValueKey('add-rom-folder'),
                      tooltip: 'Add a folder',
                      icon: const Icon(Icons.add_rounded),
                      onPressed: () => _addFolder(context),
                    ),
                    child: state.settings.romFolders.isEmpty
                        ? const Text(
                            'Add your ROMs folder (or one per system) to '
                            'report what\'s on this device.',
                          )
                        : Column(
                            children: [
                              for (final f in state.settings.romFolders)
                                ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.folder_rounded),
                                  title: Text(f),
                                  trailing: IconButton(
                                    tooltip: 'Remove',
                                    icon: const Icon(Icons.close_rounded),
                                    onPressed: () => state.removeRomFolder(f),
                                  ),
                                ),
                            ],
                          ),
                  ),
                  // Build 12: emulators kept somewhere cc doesn't look.
                  if (Platform.isWindows)
                    _Card(
                      title: 'Emulator folders',
                      action: IconButton(
                        key: const ValueKey('add-app-folder'),
                        tooltip: 'Look in another folder',
                        icon: const Icon(Icons.add_rounded),
                        onPressed: () async {
                          final path = await pickFolder(context);
                          if (path != null) await state.addAppFolder(path);
                        },
                      ),
                      child: state.settings.appFolders.isEmpty
                          ? const Text(
                              'cc already looks in installed programs, the '
                              'Start menu, Steam, Store apps and EmuDeck / '
                              'RetroBat / LaunchBox folders. Add a folder '
                              'if your emulators live somewhere else.',
                            )
                          : Column(
                              children: [
                                for (final f in state.settings.appFolders)
                                  ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(
                                      Icons.sports_esports_rounded,
                                    ),
                                    title: Text(f),
                                    trailing: IconButton(
                                      tooltip: 'Remove',
                                      icon: const Icon(Icons.close_rounded),
                                      onPressed: () => state.removeAppFolder(f),
                                    ),
                                  ),
                              ],
                            ),
                    ),
                  if (Platform.isWindows)
                    _Card(
                      title: 'Phone hotspot',
                      child: _Hotspot(state: state),
                    ),
                  // Build 14: runs quietly and keeps itself up to date.
                  if (state.canSelfUpdate || Platform.isWindows)
                    _Card(
                      title: 'In the background',
                      child: _Background(state: state),
                    ),
                  _Card(
                    title: 'Privacy',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Only phones that scanned the code can read this '
                          'device\'s details, and only over your own Wi-Fi. '
                          'Nothing about you is sent to the internet. cc only goes online to '
                          'fetch its own updates: once a day if "Update by itself" is on, or '
                          'when you press Check for updates.',
                        ),
                        const SizedBox(height: 6),
                        OutlinedButton.icon(
                          key: const ValueKey('forget-phones'),
                          icon: const Icon(Icons.link_off_rounded),
                          label: const Text('Forget paired phones'),
                          onPressed: () => _forget(context),
                        ),
                      ],
                    ),
                  ),
                  // Build 9: update cc from here.
                  UpdateRow(appBuild: appBuild),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  // Build 8: a folder browser instead of typing a path.
  Future<void> _addFolder(BuildContext context) async {
    final path = await pickFolder(context);
    if (path != null) await state.addRomFolder(path);
  }

  Future<void> _forget(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Forget paired phones?'),
        content: const Text(
          'Phones will need to scan the new code to see this device again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Forget'),
          ),
        ],
      ),
    );
    if (ok == true) await state.forgetPhones();
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.state, required this.report});
  final CompanionState state;
  final DeviceReport? report;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sub = [
      ?report?.maker,
      ?report?.model,
      ?report?.os,
    ].where((s) => s.trim().isNotEmpty).join(' · ');
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF2A1F6E), Color(0xFF6C5CE7)],
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.sports_esports_rounded,
              color: Colors.white,
              size: 30,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  key: const ValueKey('rename'),
                  onTap: () => _rename(context),
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          state.settings.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.edit_rounded,
                        color: Colors.white70,
                        size: 16,
                      ),
                    ],
                  ),
                ),
                if (sub.isNotEmpty)
                  Text(sub, style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 4),
                Text(
                  state.pairing == null
                      ? '○ Offline'
                      : '● Ready for Calm Tasks',
                  style: TextStyle(
                    color: state.pairing == null
                        ? scheme.errorContainer
                        : const Color(0xFF8CF0B0),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Build 8: pick a name (typing only if you want to).
  Future<void> _rename(BuildContext context) async {
    final r = state.lastReport;
    final ideas = <String>{
      for (final n in [
        r?.model ?? '',
        [r?.maker ?? '', r?.model ?? ''].where((s) => s.isNotEmpty).join(' '),
        Platform.localHostname,
        'Gaming PC',
        'Handheld',
        'Living room',
      ])
        if (n.trim().isNotEmpty && n.trim() != state.settings.name) n.trim(),
    };
    final v = await showDialog<String>(
      context: context,
      builder: (d) => SimpleDialog(
        title: const Text('Device name'),
        children: [
          for (final n in ideas)
            SimpleDialogOption(
              key: ValueKey('name-$n'),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              onPressed: () => Navigator.pop(d, n),
              child: Text(n, style: const TextStyle(fontSize: 16)),
            ),
          SimpleDialogOption(
            key: const ValueKey('name-type'),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            onPressed: () => Navigator.pop(d, '\u0000type'),
            child: const Text('⌨ Type a name…', style: TextStyle(fontSize: 16)),
          ),
        ],
      ),
    );
    if (v == null || !context.mounted) return;
    if (v != '\u0000type') {
      await state.rename(v);
      return;
    }
    final c = TextEditingController(text: state.settings.name);
    final t = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Device name'),
        content: TextField(
          controller: c,
          autofocus: true,
          onSubmitted: (v) => Navigator.pop(d, v),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (t != null) await state.rename(t);
  }
}

class _ReportView extends StatelessWidget {
  const _ReportView(this.r);
  final DeviceReport r;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    String gb(int mb) => mb >= 1024 ? '${(mb / 1024).round()} GB' : '$mb MB';
    Widget row(String a, String? b) => b == null || b.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                SizedBox(
                  width: 110,
                  child: Text(
                    a,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
                Expanded(
                  child: Text(
                    b,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          );
    final bat = r.battery;
    final roms = r.roms.fold(0, (n, x) => n + x.count);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        row('System', [?r.os, ?r.osVersion].join(' · ')),
        row('Chip', r.cpu),
        row('Memory', r.ramMb == null ? null : gb(r.ramMb!)),
        if (bat != null)
          row(
            'Battery',
            [
              if (bat.percent != null) '${bat.percent}%',
              if (bat.charging == true) 'charging',
              if (bat.healthPercent != null) 'health ${bat.healthPercent}%',
            ].join(' · '),
          ),
        for (final s in r.storage) ...[
          const SizedBox(height: 6),
          Text('${s.mount}  ·  ${gb(s.freeMb)} free of ${gb(s.totalMb)}'),
          const SizedBox(height: 3),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: s.totalMb == 0 ? 0 : 1 - s.freeMb / s.totalMb,
              minHeight: 6,
            ),
          ),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            Chip(label: Text('${r.games.length} Steam games')),
            Chip(label: Text('$roms ROMs')),
            Chip(label: Text('${r.apps.length} apps')),
          ],
        ),
        // Build 11: say what couldn't be read this time.
        if (r.problems.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            'Couldn’t read: ${r.problems.join(' · ')}',
            key: const ValueKey('report-problems'),
            style: TextStyle(
              color: Theme.of(context).colorScheme.error,
              fontSize: 12.5,
            ),
          ),
        ],
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.child, this.action});
  final String title;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 16,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              ?action,
            ],
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}

/// Build 3: trust your phone's hotspot so Calm Tasks can reach this PC
/// while you're out. Only the phone itself (the hotspot's gateway) is let
/// in, on Calm Companion's port.
class _Hotspot extends StatelessWidget {
  const _Hotspot({required this.state});
  final CompanionState state;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final n = state.network;
    final here = state.trustedHere;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          n == null
              ? 'Connected to your phone\'s hotspot? Tap Refresh, then '
                    'trust it here so Calm Tasks can reach this PC.'
              : here != null
              ? '✅ ${n.name} is trusted. Your phone can reach this PC on it.'
              : state.blockedHere
              ? 'On ${n.name}. Windows treats it as a public network and '
                    'blocks your phone. If this is your phone\'s hotspot, '
                    'trust it.'
              : 'On ${n.name}. Your phone can reach this PC here.',
        ),
        if (n != null && here == null && isPrivateIPv4(n.gateway)) ...[
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const ValueKey('trust-network'),
            icon: state.trusting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.wifi_tethering_rounded),
            label: const Text('Trust this network (my hotspot)'),
            onPressed: state.trusting ? null : () => _trust(context),
          ),
          const SizedBox(height: 4),
          Text(
            'Windows asks first. Only your phone (${n.gateway}) is let in, '
            'and it still needs the pairing code.',
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5),
          ),
        ],
        for (final t in state.settings.trusted)
          ListTile(
            key: ValueKey('trusted-${t.ruleName}'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.wifi_tethering_rounded),
            title: Text(t.name),
            subtitle: Text('Phone at ${t.gateway}'),
            trailing: TextButton(
              onPressed: state.trusting ? null : () => state.untrust(t),
              child: const Text('Remove'),
            ),
          ),
      ],
    );
  }

  Future<void> _trust(BuildContext context) async {
    final ok = await state.trustNetwork();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Trusted. Open Calm Tasks and check your PC: it finds it '
                    'on the hotspot by itself.'
              : "Didn't change anything (Windows said no or was closed).",
        ),
      ),
    );
  }
}

/// Build 14: start with Windows, update by itself.
class _Background extends StatelessWidget {
  const _Background({required this.state});
  final CompanionState state;

  @override
  Widget build(BuildContext context) {
    final s = state.settings;
    final last = s.lastUpdateCheck;
    final checked = last == null
        ? 'Not checked yet'
        : 'Last checked ${_ago(DateTime.now().difference(last))}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (Platform.isWindows) ...[
          const Text(
            'Closing this window keeps cc running in the tray (by the clock), '
            'so your phone can always reach it. Quit from the tray icon.',
          ),
          SwitchListTile(
            key: const ValueKey('start-with-windows'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Start with Windows'),
            subtitle: const Text('Quietly, with no window'),
            value: s.startWithWindows,
            onChanged: state.setStartWithWindows,
          ),
        ],
        if (Platform.isAndroid)
          SwitchListTile(
            key: const ValueKey('run-in-background'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Keep running in the background'),
            subtitle: const Text(
              'Your phone can check this device any time. Shows a quiet '
              'notification; uses no extra battery while the device sleeps',
            ),
            value: s.runInBackground,
            onChanged: state.setRunInBackground,
          ),
        if (state.canSelfUpdate)
          SwitchListTile(
            key: const ValueKey('auto-update'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Update by itself'),
            subtitle: Text(
              state.pendingBuild != null
                  ? Platform.isAndroid
                        ? 'Build ${state.pendingBuild} is downloaded: tap the '
                              'notification to install'
                        : 'Build ${state.pendingBuild} is ready: it installs once '
                              'you stop playing'
                  : Platform.isAndroid
                  ? 'Downloads once a day; Android asks you to tap Install · $checked'
                  : 'Once a day, never while a game is running · $checked',
            ),
            value: s.autoUpdate,
            onChanged: state.setAutoUpdate,
          ),
      ],
    );
  }
}

String _ago(Duration d) => d.inMinutes < 2
    ? 'just now'
    : d.inHours < 1
    ? '${d.inMinutes} min ago'
    : d.inDays < 1
    ? '${d.inHours} h ago'
    : '${d.inDays} d ago';
