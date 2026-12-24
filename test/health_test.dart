import 'package:calm_companion/collect/collector.dart';
import 'package:calm_companion/collect/linux_info.dart';
import 'package:calm_companion/core/report.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Windows health JSON → HealthInfo', () {
    final h = parseWinHealth({
      'cpuTemp': 61.4,
      'load': 23,
      'ramFreeMb': 6120,
      'uptimeMin': 380,
      'cycles': 142,
      'disks': {
        'name': 'WD PC SN740 ',
        'status': 'Healthy',
        'wear': 3,
        'temp': 44,
      },
    });
    expect(h.cpuTempC, 61);
    expect(h.batteryCycles, 142);
    expect(h.disks.single.name, 'WD PC SN740');
    expect(h.disks.single.status, 'Healthy');
    expect(h.disks.single.tempC, 44);
  });

  test('health survives the report round trip; empty is left out', () {
    final r = DeviceReport(
      at: DateTime.utc(2026, 12, 24),
      deviceId: 'd',
      name: 'Legion Go',
      kind: 'windows',
      health: const HealthInfo(
        cpuTempC: 58,
        disks: [DiskHealth('SSD', status: 'Healthy', wearPercent: 2)],
      ),
    );
    final back = DeviceReport.fromJson(r.toJson());
    expect(back.health!.cpuTempC, 58);
    expect(back.health!.disks.single.wearPercent, 2);
    final empty = DeviceReport(
      at: DateTime.utc(2026),
      deviceId: 'd',
      name: 'x',
      kind: 'linux',
      health: const HealthInfo(),
    );
    expect(empty.toJson().containsKey('health'), isFalse);
  });

  test('linux meminfo and uptime', () {
    expect(memAvailableMb('MemAvailable:    2048000 kB'), 2000);
    expect(uptimeMinutes('3600.5 1200.0'), 60);
  });
}
