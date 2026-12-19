import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:way/theme/way_colors.dart';
import 'package:way/widgets/rust_bonus_card.dart';

void main() {
  const c = WayColors.dark;

  int hex(Color x) => x.toARGB32() & 0xFFFFFF;

  test('scala colore del bonus: neon fino a +5%, lilla da +50%', () {
    expect(hex(bonusColor(c, 0)), hex(c.accent));
    expect(hex(bonusColor(c, 0.05)), hex(c.accent));
    expect(hex(bonusColor(c, 0.5)), hex(c.media));
    expect(hex(bonusColor(c, 0.9)), hex(c.media));
  });

  test('a +15% il colore e\' gia\' visibilmente diverso dal neon', () {
    final x = bonusColor(c, 0.15);
    // Il blu, assente nel neon, sale in modo netto gia' al primo terzo.
    expect((x.b * 255).round(), greaterThan(80));
    expect(hex(x), isNot(hex(c.accent)));
  });

  test('passaggio monotono: il blu cresce con il bonus', () {
    var prev = -1.0;
    for (var b = 0.05; b <= 0.5; b += 0.05) {
      final blue = bonusColor(c, b).b;
      expect(blue, greaterThanOrEqualTo(prev));
      prev = blue;
    }
  });
}
