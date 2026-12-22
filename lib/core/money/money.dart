/// Exact integer-paisa monetary representation (zero floating point arithmetic).
class Money implements Comparable<Money> {
  const Money(this.paisa);

  final int paisa;

  static const Money zero = Money(0);

  factory Money.fromTakaInt(int taka) => Money(taka * 100);

  /// Parses decimal string like "10000.50" or "1,00,000.00" safely into paisa.
  factory Money.parse(String raw) {
    final cleaned = raw.replaceAll('৳', '').replaceAll(',', '').trim();
    if (cleaned.isEmpty) return Money.zero;
    final neg = cleaned.startsWith('-');
    final unsigned = neg ? cleaned.substring(1) : cleaned;
    final parts = unsigned.split('.');
    if (parts.length > 2) {
      throw FormatException('Invalid money format: $raw');
    }
    final whole = parts[0].isEmpty ? 0 : int.parse(parts[0]);
    final fracStr = parts.length == 2 ? parts[1] : '';
    final paddedFrac = fracStr.padRight(2, '0').substring(0, 2);
    final frac = int.parse(paddedFrac);
    final total = whole * 100 + frac;
    return Money(neg ? -total : total);
  }

  Money operator +(Money other) => Money(paisa + other.paisa);
  Money operator -(Money other) => Money(paisa - other.paisa);
  Money operator -() => Money(-paisa);

  bool get isNegative => paisa < 0;
  bool get isPositive => paisa > 0;
  bool get isZero => paisa == 0;

  /// South Asian digit grouping: e.g., ৳1,00,000.00 or +৳5,000.00 / −৳5,000.00.
  String format({bool showPlusSign = false}) {
    final neg = paisa < 0;
    final absPaisa = paisa.abs();
    final whole = absPaisa ~/ 100;
    final frac = (absPaisa % 100).toString().padLeft(2, '0');
    final grouped = _formatSouthAsianInt(whole);
    final sign = neg ? '−' : (showPlusSign && paisa > 0 ? '+' : '');
    return '$sign৳$grouped.$frac';
  }

  static String _formatSouthAsianInt(int value) {
    final s = value.toString();
    if (s.length <= 3) return s;
    final lastThree = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final chunks = <String>[];
    while (rest.length > 2) {
      chunks.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) {
      chunks.insert(0, rest);
    }
    return '${chunks.join(',')},$lastThree';
  }

  /// Largest-remainder deterministic split across basis points summing to 10000.
  static List<Money> splitLargestRemainder(Money total, List<int> basisPoints) {
    assert(basisPoints.isNotEmpty);
    assert(basisPoints.fold<int>(0, (a, b) => a + b) == 10000);
    final sign = total.paisa < 0 ? -1 : 1;
    final absTotal = total.paisa.abs();
    final baseParts = <int>[];
    final remainders = <({int idx, int rem})>[];
    var sumBase = 0;
    for (var i = 0; i < basisPoints.length; i++) {
      final prod = absTotal * basisPoints[i];
      final q = prod ~/ 10000;
      final r = prod % 10000;
      baseParts.add(q);
      sumBase += q;
      remainders.add((idx: i, rem: r));
    }
    final leftover = absTotal - sumBase;
    remainders.sort((a, b) {
      final c = b.rem.compareTo(a.rem);
      return c != 0 ? c : a.idx.compareTo(b.idx);
    });
    for (var k = 0; k < leftover; k++) {
      baseParts[remainders[k].idx] += 1;
    }
    return baseParts.map((p) => Money(sign * p)).toList();
  }

  @override
  int compareTo(Money other) => paisa.compareTo(other.paisa);

  @override
  bool operator ==(Object other) => other is Money && other.paisa == paisa;

  @override
  int get hashCode => paisa.hashCode;

  @override
  String toString() => format();
}
