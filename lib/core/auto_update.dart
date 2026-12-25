/// Build 14: cc keeps itself up to date (once a day) and stays out of the
/// way while you play. Pure helpers; the work is in CompanionState.
library;

/// Check about once a day (20 h, so a daily sign-in time can drift).
bool shouldCheck(DateTime? last, DateTime now) =>
    last == null || now.difference(last) >= const Duration(hours: 20);

/// Steam's running game id from `reg query …\Valve\Steam /v RunningAppID`
/// (Windows) or `registry.vdf` (Linux). 0 when nothing runs; null when
/// the text doesn't say.
int? runningAppId(String text) {
  final reg = RegExp(r'RunningAppID\s+REG_DWORD\s+0x([0-9a-fA-F]+)')
      .firstMatch(text);
  if (reg != null) return int.tryParse(reg.group(1)!, radix: 16);
  final vdf = RegExp(r'"RunningAppID"\s+"(\d+)"').firstMatch(text);
  if (vdf != null) return int.tryParse(vdf.group(1)!);
  return null;
}

/// A game is running when Steam says so (unknown = not playing).
bool playingFrom(String text) => (runningAppId(text) ?? 0) != 0;
