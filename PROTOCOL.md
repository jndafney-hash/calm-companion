# Calm Companion protocol, v1

Calm Companion runs on a gaming device (Windows, SteamOS/Linux, Android,
or a Linux handheld via the script) and answers Calm Tasks on the phone
over the home Wi-Fi. Nothing is sent to the internet. Calm Tasks keeps a
copy of this file; change both together and bump `protocol`.

## Pairing

The companion shows a QR code (and the same text) holding:

    calmcompanion://pair?v=1&h=<ip>&p=<port>&t=<token>&n=<device name>

- `token`: 32 random bytes, base64url, made on first run, kept on the
  device. "Forget phones" makes a new one (old pairings stop working).
- Default port: 47823 (the next free one if taken).

## Endpoints (HTTP, JSON, UTF-8)

| Path          | Auth | Returns |
|---------------|------|---------|
| `GET /v1/hello`  | none | `{"protocol":1,"app":"calm-companion","name":…,"kind":…}` |
| `GET /v1/report` | `Authorization: Bearer <token>` | the device report |

Wrong or missing token → 401 with no body. Anything else → 404.
The handheld script serves the same report as a file at
`/<token>/v1/report` (busybox httpd can't check headers).

## Report

```json
{
  "protocol": 1,
  "at": "2026-12-24T18:00:00Z",
  "deviceId": "stable random id",
  "name": "Legion Go 2",
  "kind": "windows | steamos | linux | android | handheld",
  "os": "Windows 11 Home", "osVersion": "10.0.26100",
  "maker": "Lenovo", "model": "83N0", "cpu": "AMD Ryzen Z2 Extreme",
  "ramMb": 32768,
  "storage": [{"mount": "C:", "totalMb": 953000, "freeMb": 410000}],
  "battery": {"percent": 80, "charging": true, "healthPercent": 96},
  "health": {"cpuTempC": 61, "gpuTempC": 55, "batteryTempC": 31,
             "cpuLoadPercent": 23, "ramFreeMb": 6120, "uptimeMin": 380,
             "batteryCycles": 142,
             "disks": [{"name": "WD PC SN740", "status": "Healthy",
                        "wearPercent": 3, "tempC": 44}]},
  "apps": [{"name": "RetroArch", "version": "1.19.1"}],
  "games": [{"source": "steam", "id": "1245620", "title": "ELDEN RING",
             "sizeMb": 61000, "installed": true}],
  "roms": [{"system": "snes", "folder": "/roms/snes", "count": 112,
            "sizeMb": 210}]
}
```

`games` holds installed Steam games and, from build 2, owned games from
other launchers on the device with `installed: false` (or true when the
launcher says so): `source` is `gog`, `epic`, `xbox`, `playstation`,
`steam`, `ubisoft`, `ea`, `battlenet` or `amazon` (GOG Galaxy reports every
store linked in it), `id` is that store's id (Epic: `namespace:catalogId`
from catcache, or the app name from Heroic).

Unknown fields are ignored; missing fields mean "not known".

`health` (build 7, optional; every field optional): read on the device
itself. Windows: thermal zones, CPU load, free RAM, uptime, battery cycle
count, each physical disk's health status (+ wear and temperature where
Windows gives them). Linux/SteamOS: hwmon temperatures, MemAvailable,
uptime, battery cycles. Android: battery temperature, free RAM, uptime.

Build 11 (optional, protocol stays 1): `family` (the maker's model name,
e.g. "Legion Go 2 8AHP2", when `model` is only a type number), `gpu`,
`display` (`{"width","height","refreshHz"}`), `battery.designWh` (size
when new) and `problems` (parts of the check that failed this time, e.g.
`"disks: no answer in time"`). On Windows the check runs as separate
parts with their own time limits, so one slow part no longer empties the
rest.

Build 12 (optional, protocol stays 1): gaming apps in `apps` carry
`source` (`installed`, `start`, `store`, `folder`, `steam`, `android`),
`path` (exe, folder or Android package) and `icon` (the app's own icon,
a small PNG, base64). Windows looks in installed programs, Start menu
shortcuts, Microsoft Store apps, EmuDeck / RetroBat / LaunchBox /
RetroArch folders and the folders added under "Emulator folders";
Android lists launcher apps. Other installed programs come as before
(name and version only). Games carry `path`: the library folder they're
installed in, so the phone can tell which drive they're on.

Build 15 (optional, protocol stays 1):

- The report carries `companion`: how cc itself is set up, for the
  phone's "all set?" card: `{"build": 15, "autoUpdate": true,
  "background": true, "romFolders": 2, "appFolders": 0,
  "canSelfUpdate": true, "updateReady": 16}` (`background` = Start with
  Windows / Android's Keep running in the background; null elsewhere;
  `updateReady` only when an update is downloaded and waiting).
- `GET /v1/apps` (same Bearer token) → `{"apps": [AppInfo…]}`: every app
  on the device, by name, for "+ App" on the phone. Android: every
  launcher app with its package as `path` and a 48 px icon. Elsewhere:
  everything the last check found (installed programs; gaming apps with
  exe and icon). Only asked for when you open the picker.

Build 16 (optional, protocol stays 1): the 3D printing page's helper,
on Windows and Linux PCs only (others answer 404). Same Bearer token.

- `GET /v1/print` → `{"studio": true, "canOpenLinks": true}` (whether
  Bambu Studio is installed).
- `POST /v1/print/model?name=<file name>`, body = the file (STL, 3MF,
  OBJ, STEP; ≤ 80 MB; its first bytes must match its kind) → saved in
  Documents/Calm Prints and opened in Bambu Studio, where you pick the
  printer and press Print. `{"ok": true}` or `{"ok": false, "message"}`.
- `POST /v1/print/link`, body `{"url": "https://makerworld.com/…"}` →
  opens it in the PC's browser. Only https MakerWorld / Printables
  pages. `{"ok": true}`.

cc never prints, slices or talks to a printer itself, and fetches
nothing from the internet for these.
