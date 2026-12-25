/// Build 12: gaming apps (emulators, tools, stores and launchers) on this
/// device, looked for in more places than the installed-programs list,
/// each with its own icon read from the app itself.
library;

import 'dart:convert';

import '../core/report.dart';

/// Names that make an app a gaming app. Words that are also ordinary
/// words are matched whole (`\b`).
const gamingAppWords = [
  'retroarch',
  'duckstation',
  'pcsx2',
  'aethersx2',
  'nethersx2',
  'dolphin',
  'ryujinx',
  'yuzu',
  'citron',
  r'\beden\b',
  'sudachi',
  'ppsspp',
  'cemu',
  'xenia',
  'rpcs3',
  'lime3ds',
  'azahar',
  'citra',
  'vita3k',
  'melonds',
  'mgba',
  'flycast',
  'redream',
  r'\bmame',
  'scummvm',
  'dosbox',
  'bsnes',
  'snes9x',
  'mesen',
  'project64',
  'simple64',
  r'\bares\b',
  'xemu',
  'shadps4',
  'bizhawk',
  'pegasus',
  'es-de',
  'emulationstation',
  'emudeck',
  'retrobat',
  'launchbox',
  'playnite',
  'steam rom manager',
  'steam-rom-manager',
  'handheld companion',
  'handheldcompanion',
  'legion space',
  'legionspace',
  'rivatuner',
  r'\brtss\b',
  'afterburner',
  'steam',
  'gog galaxy',
  'galaxyclient',
  'epic games',
  'gamingapp',
  'xbox',
  r'\bea app\b',
  'ubisoft connect',
  'battle.net',
  'amazon games',
  'heroic',
  'winhanced',
  'moonlight',
  'sunshine',
  'parsec',
  'ds4windows',
  'lossless scaling',
  'special k',
  'reshade',
];

/// Apps sold on Steam, by app id (a game title alone can't tell: "Ecco
/// the Dolphin" isn't the emulator).
const steamAppIds = {'1118310': 'RetroArch', '993090': 'Lossless Scaling'};

/// Never icons for these: helpers that come with the apps above.
const _notApps =
    'unins|crash|update|setup|redist|helper|vc_|webhelper|service|overlay|'
    r'identity ?provider|speech ?to ?text|tcui|gaming ?services|game ?bar';

final gamingAppPattern = RegExp(gamingAppWords.join('|'), caseSensitive: false);
final _notAppPattern = RegExp(_notApps, caseSensitive: false);

bool isGamingAppName(String name) =>
    gamingAppPattern.hasMatch(name) && !_notAppPattern.hasMatch(name);

/// The PowerShell that lists apps: installed programs (all, as before),
/// plus Start menu shortcuts, Microsoft Store apps and emulator folders
/// (EmuDeck, RetroBat, LaunchBox, RetroArch, and [extraFolders]) for
/// gaming apps. Each gaming app comes with its exe (or Store logo) so
/// its icon can be read.
String winAppsScript(List<String> extraFolders) {
  final re = gamingAppWords.join('|').replaceAll("'", "''");
  final not = _notApps.replaceAll("'", "''");
  final extra = jsonEncode(extraFolders).replaceAll("'", "''");
  return '''
\$ErrorActionPreference='SilentlyContinue'
\$re='$re'
\$no='$not'
\$out=New-Object System.Collections.ArrayList
function Gm(\$n){ \$n -and (\$n -match \$re) -and -not (\$n -match \$no) }
function Add(\$n,\$v,\$s,\$e,\$p){ [void]\$out.Add(@{name=[string]\$n;version=[string]\$v;source=\$s;exe=\$e;png=\$p}) }
Get-ItemProperty 'HKLM:\\Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\*','HKLM:\\Software\\WOW6432Node\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\*','HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\*' | Where-Object { \$_.DisplayName -and -not \$_.SystemComponent } | ForEach-Object {
  \$e=\$null
  if((Gm \$_.DisplayName) -and \$_.DisplayIcon){ \$e=(\$_.DisplayIcon -split ',')[0].Trim().Trim('"') }
  Add \$_.DisplayName \$_.DisplayVersion 'installed' \$e \$null
}
\$sh=New-Object -ComObject WScript.Shell
foreach(\$d in @("\$env:ProgramData\\Microsoft\\Windows\\Start Menu\\Programs","\$env:APPDATA\\Microsoft\\Windows\\Start Menu\\Programs")){
  Get-ChildItem \$d -Recurse -Filter *.lnk | Where-Object { Gm \$_.BaseName } | ForEach-Object {
    \$t=\$sh.CreateShortcut(\$_.FullName).TargetPath
    if(\$t -like '*.exe'){ Add \$_.BaseName \$null 'start' \$t \$null }
  }
}
Get-AppxPackage | Where-Object { -not \$_.IsFramework -and (Gm \$_.Name) } | ForEach-Object {
  \$n=\$_.Name; \$p=\$null
  try {
    \$m=Get-AppxPackageManifest \$_
    \$dn=[string]\$m.Package.Properties.DisplayName
    if(\$dn -and \$dn -notlike 'ms-resource*'){ \$n=\$dn }
    \$logo=[string]\$m.Package.Properties.Logo
    if(\$logo){
      \$dir=Join-Path \$_.InstallLocation (Split-Path \$logo)
      \$b=[IO.Path]::GetFileNameWithoutExtension(\$logo)
      \$f=Get-ChildItem \$dir -Filter "\$b*.png" | Where-Object { \$_.Length -lt 90000 } | Sort-Object Length | Select-Object -Last 1
      if(\$f){ \$p=\$f.FullName }
    }
  } catch {}
  if(\$_.Name -eq 'Microsoft.GamingApp'){ \$n='Xbox' }
  Add \$n \$_.Version 'store' \$null \$p
}
\$dirs=@("\$env:APPDATA\\emudeck\\Emulators","\$env:USERPROFILE\\emudeck\\Emulators","C:\\Emulation\\tools","C:\\RetroBat\\emulators","\$env:USERPROFILE\\LaunchBox\\Emulators","C:\\LaunchBox\\Emulators","C:\\RetroArch-Win64","C:\\RetroArch")
\$dirs+=@(ConvertFrom-Json '$extra')
foreach(\$d in \$dirs){
  if(\$d -and (Test-Path \$d)){
    Get-ChildItem \$d -Recurse -Depth 3 -Filter *.exe | Where-Object { Gm \$_.BaseName } | Select-Object -First 40 | ForEach-Object {
      Add \$_.BaseName \$_.VersionInfo.ProductVersion 'folder' \$_.FullName \$null
    }
  }
}
@(\$out) | ConvertTo-Json -Compress -Depth 3
''';
}

/// The PowerShell that reads each exe's icon as a PNG (base64), by path.
String winIconsScript(List<String> exes) {
  final paths = jsonEncode(exes).replaceAll("'", "''");
  return '''
\$ErrorActionPreference='SilentlyContinue'
Add-Type -AssemblyName System.Drawing
\$r=@{}
foreach(\$p in @(ConvertFrom-Json '$paths')){
  try {
    if(Test-Path \$p){
      \$i=[System.Drawing.Icon]::ExtractAssociatedIcon(\$p)
      \$bm=\$i.ToBitmap()
      \$ms=New-Object IO.MemoryStream
      \$bm.Save(\$ms,[System.Drawing.Imaging.ImageFormat]::Png)
      \$r[\$p]=[Convert]::ToBase64String(\$ms.ToArray())
    }
  } catch {}
}
\$r | ConvertTo-Json -Compress
''';
}

/// A raw row from [winAppsScript] or Android, before icons.
typedef FoundApp = ({
  String name,
  String? version,
  String source,
  String? exe,
  String? png,
});

/// Rows from the apps script's JSON (a list, or one object).
List<FoundApp> parseWinApps(Object? j) {
  final list = j is List ? j : (j is Map ? [j] : const []);
  String? s(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
  return [
    for (final a in list)
      if (a is Map && s(a['name']) != null)
        (
          name: s(a['name'])!,
          version: s(a['version']),
          source: s(a['source']) ?? 'installed',
          exe: s(a['exe']),
          png: s(a['png']),
        ),
  ];
}

/// A tidy name for an exe ("duckstation-qt-x64-ReleaseLTCG" → "duckstation").
String tidyAppName(String name) {
  final m = RegExp(
    r'^(.*?)([-_ ](qt|sdl|x64|x86|win64|win32|avx2?|release\w*|portable))+$',
    caseSensitive: false,
  ).firstMatch(name);
  return (m?.group(1) ?? name).trim();
}

/// One entry per app. Installed programs that aren't gaming apps stay
/// (the phone picks from them, as before); gaming apps found in several
/// places are kept once, preferring one with a version and an icon.
/// [icons] maps an exe or png path to its PNG (base64).
List<AppInfo> mergeApps(List<FoundApp> found, Map<String, String> icons) {
  final out = <String, AppInfo>{};
  String key(String n) {
    final m = gamingAppPattern.firstMatch(n);
    return m != null && isGamingAppName(n)
        ? m.group(0)!.toLowerCase()
        : n.toLowerCase();
  }

  for (final f in found) {
    final gaming = isGamingAppName(f.name);
    final name = f.source == 'folder' ? tidyAppName(f.name) : f.name;
    final icon = gaming ? icons[f.exe ?? ''] ?? icons[f.png ?? ''] : null;
    final a = AppInfo(
      name,
      f.version,
      source: gaming ? f.source : null,
      path: gaming ? f.exe : null,
      icon: icon,
    );
    final k = key(f.name);
    final had = out[k];
    if (had == null) {
      out[k] = a;
    } else {
      out[k] = AppInfo(
        // Installed programs have the nicest names.
        had.source == 'installed' || a.source != 'installed' ? had.name : name,
        had.version ?? a.version,
        source: had.source ?? a.source,
        path: had.path ?? a.path,
        icon: had.icon ?? a.icon,
      );
    }
  }
  return out.values.toList();
}

/// Paths whose icons are worth reading (gaming apps only, at most [max]).
List<String> iconPaths(List<FoundApp> found, {int max = 40}) {
  final seen = <String>{};
  final out = <String>[];
  for (final f in found) {
    if (!isGamingAppName(f.name)) continue;
    final p = f.exe ?? f.png;
    if (p == null || !seen.add(p)) continue;
    out.add(p);
    if (out.length >= max) break;
  }
  return out;
}
