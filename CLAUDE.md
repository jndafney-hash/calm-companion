# Calm Companion

The user calls this app **cc** for short.

A small helper that runs on the user's gaming devices and reports their
details to **Calm Tasks** (repo `jndafney-hash/calm-tasks`, the Gaming
hobby page) over the home Wi-Fi. Flutter, one codebase.

- **Targets:** Windows (Legion Go 2, PC), SteamOS / Linux (AppImage),
  Android handhelds (APK). Linux handhelds on custom firmware (Trimui
  Brick, Anbernic: muOS / CrossMix) use `scripts/handheld/CalmCompanion.sh`
  (busybox only, experimental).
- **Protocol:** `PROTOCOL.md` (pairing link, `/v1/hello`, `/v1/report`,
  report JSON). Calm Tasks keeps a copy: change both together and bump
  `protocol`.
- **Privacy:** LAN only, never the internet (one exception, build 9: cc's
  own `version.json` + build from github.com, on Check for updates and,
  build 14, once a day when "Update by itself" is on; nothing about the
  device is sent). `/v1/report` needs the
  pairing token (`Authorization: Bearer`, constant-time compare).
  "Forget paired phones" makes a new token. Never log the token.
  Everything the collectors read is read-only.

## Layout

```
lib/
  core/        pure Dart: report.dart, pairing.dart, vdf.dart, settings.dart
  collect/     collector.dart (per OS), linux_info.dart (parsers), roms.dart
  server/      server.dart (HttpServer, LAN address)
  state.dart   CompanionState (settings + server + last report)
  ui/home.dart the one screen: header, pairing QR, what it sends, ROM
               folders, privacy
scripts/handheld/CalmCompanion.sh
test/          core_test.dart + fixtures (Steam .vdf/.acf)
```

- Collectors never throw; anything unreadable is left out.
- Windows: one PowerShell call (CIM) returning JSON. Linux: /etc/os-release,
  /proc, /sys, `df -kP` (keeps /run/media: SteamOS SD cards), flatpak list,
  EmuDeck version. Android: getprop, /proc, df.
- Owned games (build 2, `core/stores.dart`, `collect/sqlite_read.dart`):
  GOG Galaxy `galaxy-2.0.db` (GameLinks + title pieces) read through the
  system SQLite (winsqlite3.dll) by dart:ffi, `?mode=ro&immutable=1`, in an
  isolate; Epic `catcache.bin` (base64 JSON, base games only); Heroic
  `store_cache/gog_library.json` + `legendary_library.json` (native and
  flatpak). Sent as `games` with `installed: false`.
- Steam games: libraryfolders.vdf + appmanifest_*.acf (StateFlags bit 4),
  Proton/runtimes skipped.

- Build 16, print helper (`core/print_helper.dart`, `collect/print_tools.dart`,
  `/v1/print*` in server.dart, PCs only): saves a model from the phone in
  Documents/Calm Prints and opens it in Bambu Studio (Process.start with
  args, no shell); opens https MakerWorld / Printables links in the
  browser (`rundll32 url.dll,FileProtocolHandler` / `xdg-open`). Names
  are cleaned (`modelFileName`), contents sniffed (`looksLikeModel`),
  80 MB cap, link bodies ≤ 4 KB. Never prints or slices itself.

## Commands

```bash
flutter pub get
flutter analyze      # must be clean before committing
flutter test         # no network; fixtures
```

## CI and releases

`.github/workflows/build.yml`: test → windows zip, Linux AppImage +
tar.gz, Android APK → `latest` release with `version.json`
(`build`, links + sha256 for each). Build number = run number
(`--dart-define=APP_BUILD`). Repo must stay public. Android APK is signed
with the debug key for now (no `ANDROID_SIGNING` secret yet).

## Calm Tasks status note (`.calm/status.json`)

Calm Tasks (Settings › Vibe code projects) reads `.calm/status.json`.
States: `question` (with `question`), `working`, `idle`; plus `session`
(this chat's https://claude.ai/code/… link), `updated` (UTC ISO) and
optional `coming: [{build, stage, eta, items}]`. Commit it on its own
(CI ignores `.calm/**`). No secrets or personal data (public repo).
Renders (mockups to review): picture at `.calm/renders/<id>.webp|png|jpg`
(< ~500 KB, new id per change) + `"renders": [{id, title, image, options[],
about, build, added}]` in the note, committed together; Calm Tasks shows a
blue ✋ and the answer comes back in chat ("🖼️ Render answer: …"). Take the
entry off once answered. Mockups only, nothing personal.

## Calm Tasks Test Run (`.calm/testrun.json`)

With every change that ships in a build, add test cases (newest first,
keep older ones): `{"rev", "cases": [{id, build, added, area, priority,
title, why, steps[], expect}]}`. Plain American English, no secrets.

## Conventions

- American English in all visible text. Keep the UI calm and simple.
- Ask before adding packages (now: qr_flutter, path_provider).
- Pushes go straight to `main`.

## Build 3: trusted hotspot

- Windows calls a phone hotspot a Public network and its firewall blocks
  us there. `core/trust.dart` + `server/trust_windows.dart`: "Phone
  hotspot" card, "Trust this network (my hotspot)" runs netsh elevated
  (one UAC prompt) to add ONE inbound rule: TCP our port, `remoteip` =
  the network's gateway (the phone), `program` = this exe. Saved in
  settings `trusted` (name + gateway); Remove deletes the rule. Only
  private gateways. The token is still required.
- Calm Tasks (build 279+) finds the PC's new address on the phone's own
  private /24s (`findCompanion`): knock on the port, then the report must
  accept the token.

## Build 4: icon
- Icon = option C "Linked buddies" (mint orb, phone + handheld, smile).
  Source SVG rendered to Android mipmaps and `windows/runner/resources/app_icon.ico`.

## Build 5: controller + touch (portable, Xbox mode)
- `gamepads` package (user OK'd). `input/pad_input.dart`: bindings (D-pad /
  left stick move, A = Enter, B = Esc), hold-to-repeat, stick 0.6 / 0.3.
- `ui/pad_navigation.dart` (in `MaterialApp.builder`): sends key events,
  up/down in reading order + scroll, glowing ring, touch hides it, keys that
  Xbox mode/Steam Input already typed aren't doubled; B pops dialogs.
- `ccTheme`: buttons ≥ 52 px, list rows 60 px. Keep everything reachable
  by D-pad; avoid typing where possible.

## Build 6: report fixes

- Windows info: PowerShell gets the script with `-EncodedCommand` (UTF-16LE
  base64) and 60 s; the multi-line `-Command` could send nothing.
- Steam path from `HKCU\Software\Valve\Steam` `SteamPath` (any drive).
- Winhanced `%LOCALAPPDATA%\Winhanced\library.db` (read-only, immutable,
  only game_id/source/name/is_installed; Apps/XCloud skipped). Never touch
  its session/auth files.

## Build 8: no typing

- ROM folders: `ui/folder_picker.dart` (`pickFolder`): found ROM folders
  (Emulation/roms, ROMs, RetroPie/roms… on every drive / SD card), places
  (Windows drives, home, /run/media cards, Android /storage), browse +
  "Use this folder". Big rows for controller and touch.
- Android: `MANAGE_EXTERNAL_STORAGE` ("All files access", asked from the
  picker through `cc/storage` in MainActivity.kt), only to read folders.
- Device name: pick from model / maker+model / host name / presets;
  "Type a name…" is still there.


## Build 9: update button

- `ui/update_row.dart` (bottom of the page): Check for updates →
  `collect/updater.dart` reads `version.json` from the `latest` release
  (`core/update.dart` `parseVersion`: github.com https links + sha256
  only), downloads, checks SHA-256 (`sha256Hex`, pure Dart), installs:
  Windows PowerShell waits for cc to exit, unzips over the app folder,
  restarts; Android FileProvider (`cc_update/` in cache) + installer;
  Linux AppImage replaces `$APPIMAGE`. Only when pressed, never automatic.

## Build 10: SD cards

- Android: `cc/storage` `volumes` (StorageManager.storageVolumes, or the
  roots of getExternalFilesDirs before Android 11) → `androidVolumes()`;
  the picker adds them (listing /storage is often refused).
- SteamOS: /run/media/<card> (newer) and /run/media/deck/<card> (older).

## Build 14: background + updates itself

- Windows runner: one copy (`Local\\CalmCompanionOne` mutex; a second
  start posts `kShowMessage` to the first), tray icon (Shell_NotifyIcon,
  click = show, right-click = Open / Quit, re-added on TaskbarCreated),
  WM_CLOSE hides, `--background` = never shows at start.
- `collect/autostart.dart` `Background`: HKCU Run value `CalmCompanion` =
  `"<exe>" --background` (rewritten each start, removed when off);
  `playing()` = Steam `RunningAppID` != 0 (reg on Windows, registry.vdf on
  Linux).
- `CompanionState.autoUpdate()`: 2 min after start, then hourly; online
  only when `shouldCheck` (20 h). Downloads, then installs when not
  playing (`Updater.install(background: true)` restarts with
  `--background`). Windows + AppImage only; Android is build 15. Local
  builds (appBuild 0) never update.
- Settings: `startWithWindows`, `autoUpdate` (both default on),
  `lastUpdateCheck`. Home: "In the background" card.

## Build 15

- Android background: one FlutterEngine (`CcEngine`, cached) runs cc;
  `MainActivity` borrows it (`shouldDestroyEngineWithHost` false).
  `CcService` (foreground, `specialUse`, IMPORTANCE_MIN notification, no
  wake locks) keeps the process alive; `BootReceiver` (BOOT_COMPLETED,
  MY_PACKAGE_REPLACED) restarts it if wanted (prefs `cc`/`background`).
  The `cc/storage` channel lives in `CcChannel` (application context;
  activity-only calls use `CcEngine.activity`).
- Android updates download by themselves (`autoUpdate`); `updateReady`
  turns the notification into "tap to install"; the tap sets
  `openedForUpdate`, and `installIfTapped` opens the installer.
- Report `companion` (setup) and `GET /v1/apps` (every app), see PROTOCOL.md.
