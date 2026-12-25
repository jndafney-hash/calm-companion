import 'package:calm_companion/collect/collector.dart';
import 'package:calm_companion/core/report.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'each Windows part fills its own fields; a missing one leaves the rest',
    () {
      final b = BaseInfo('windows');
      applyWinParts(b, {
        'system': {
          'os': 'Microsoft Windows 11 Home',
          'osVersion': '10.0.26100',
          'maker': 'LENOVO',
          'model': '83N0',
          'family': 'Legion Go 2 8AHP2',
          'cpu': 'AMD Ryzen Z2 Extreme w/ Radeon 890M Graphics',
          'ramMb': 32000,
          'gpu': 'AMD Radeon(TM) 890M Graphics',
          'width': 1920,
          'height': 1200,
          'hz': 144,
        },
        // A single drive comes back as an object, not a list.
        'drives': {'mount': 'C:', 'totalMb': 953000, 'freeMb': 214000},
        'battery': {
          'percent': 80,
          'charging': true,
          'full': 68000,
          'design': 74000,
        },
        'health': null, // timed out
        'disks': null,
        'apps': [
          {'name': 'RetroArch', 'version': '1.20'},
          {'name': 'RetroArch', 'version': '1.20'},
        ],
      });
      expect(b.family, 'Legion Go 2 8AHP2');
      expect(b.gpu, contains('890M'));
      expect(b.display!.refreshHz, 144);
      expect(b.storage.single.mount, 'C:');
      expect(b.battery!.designWh, 74);
      expect(b.battery!.healthPercent, 92);
      expect(b.health, isNull);
      expect(b.apps, hasLength(1));
    },
  );

  test('new report fields go out and come back', () {
    final r = DeviceReport(
      at: DateTime.utc(2026, 12, 25),
      deviceId: 'x',
      name: 'Go',
      kind: 'windows',
      family: 'Legion Go 2 8AHP2',
      gpu: 'Radeon 890M',
      display: const DisplayInfo(width: 1920, height: 1200, refreshHz: 144),
      battery: const BatteryInfo(designWh: 74),
      problems: const ['disks: no answer in time'],
    );
    final back = DeviceReport.fromJson(r.toJson());
    expect(back.family, 'Legion Go 2 8AHP2');
    expect(back.display!.refreshHz, 144);
    expect(back.battery!.designWh, 74);
    expect(back.problems, ['disks: no answer in time']);
  });

  test('PowerShell scripts are sent UTF-16LE base64', () {
    expect(encodePowerShell('ab'), 'YQBiAA==');
  });
}
