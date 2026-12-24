import 'package:calm_companion/core/stores.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Winhanced rows become games; apps and cloud are skipped', () {
    final g = parseWinhancedRows([
      ['1245620', 'Steam', 'Elden Ring', '1'],
      ['abc', 'Xbox', 'Halo Infinite', '0'],
      ['x', 'Apps', 'Discord', '1'],
      ['y', 'XCloud', 'Forza', '0'],
      ['z', 'GOG', 'Hades', '1'],
    ]);
    expect(g.map((x) => x.title), ['Elden Ring', 'Halo Infinite', 'Hades']);
    expect(g[0].source, 'steam');
    expect(g[1].installed, isFalse);
  });
}
