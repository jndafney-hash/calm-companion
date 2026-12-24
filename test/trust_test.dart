import 'package:calm_companion/core/settings.dart';
import 'package:calm_companion/core/trust.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('rule lets in only the phone, on our port, for this program', () {
    const t = TrustedNetwork('Galaxy S26 "hotspot"', '10.92.7.1');
    expect(t.ruleName, 'Calm Companion trusted Galaxy S26 hotspot');
    final a = addRuleArgs(t, 47823, r'C:\Apps\Calm Companion\calm.exe');
    expect(a, contains('remoteip=10.92.7.1'));
    expect(a, contains('localport=47823'));
    expect(a, contains('dir=in'));
    final ps = elevatedNetsh(a);
    expect(ps, contains('-Verb RunAs'));
    expect(ps, contains('name="Calm Companion trusted Galaxy S26 hotspot"'));
    expect(ps, contains(r'program="C:\Apps\Calm Companion\calm.exe"'));
    expect(deleteRuleArgs(t).last, 'name=${t.ruleName}');
  });

  test('only private gateways are trusted; network info parses', () {
    expect(isPrivateIPv4('192.168.43.1'), isTrue);
    expect(isPrivateIPv4('8.8.8.8'), isFalse);
    expect(isPrivateIPv4('1.2.3'), isFalse);
    expect(
      TrustedNetwork.fromJson({'name': 'x', 'gateway': '8.8.8.8'}),
      isNull,
    );
    final n = NetworkInfo.fromJson({
      'name': 'Phone',
      'cat': 'Public',
      'gw': '10.92.7.1',
    })!;
    expect(n.isPublic, isTrue);
    expect(n.gateway, '10.92.7.1');
  });

  test('trusted networks are saved with the settings', () {
    final s = CompanionSettings(
      deviceId: 'd',
      token: 't',
      name: 'PC',
      trusted: const [TrustedNetwork('Phone', '10.92.7.1')],
    );
    final t = (s.toJson()['trusted'] as List).single as Map;
    expect(TrustedNetwork.fromJson(t)!.gateway, '10.92.7.1');
  });
}
