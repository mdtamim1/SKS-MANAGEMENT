import 'package:flutter_test/flutter_test.dart';
import 'package:sks_management/core/money/money.dart';

void main() {
  group('Money & South Asian Formatting', () {
    test('formats South Asian lakh grouping accurately', () {
      expect(const Money(10000000).format(), '৳1,00,000.00');
      expect(const Money(18540000).format(), '৳1,85,400.00');
      expect(const Money(500000).format(showPlusSign: true), '+৳5,000.00');
      expect(const Money(-500000).format(), '−৳5,000.00');
      expect(Money.parse('৳1,00,000.50').paisa, 10000050);
    });

    test('largest remainder splits 100.00 three ways to 33.34 + 33.33 + 33.33', () {
      final parts = Money.splitLargestRemainder(
        const Money(10000),
        [3334, 3333, 3333],
      );
      expect(parts.map((m) => m.paisa).toList(), [3334, 3333, 3333]);
      expect(parts.fold<int>(0, (a, b) => a + b.paisa), 10000);

      // Equal 3-way basis points (3333/3333/3334) on odd 10001 paisa
      final oddParts = Money.splitLargestRemainder(
        const Money(10001),
        [3333, 3333, 3334],
      );
      expect(oddParts.fold<int>(0, (a, b) => a + b.paisa), 10001);
    });

    test('10,000 split two equal ways gives 5,000 each', () {
      final parts = Money.splitLargestRemainder(
        const Money(1000000),
        [5000, 5000],
      );
      expect(parts.map((m) => m.paisa).toList(), [500000, 500000]);
    });
  });
}
