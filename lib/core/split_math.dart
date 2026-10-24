import '../data/db/database.dart';
import 'money.dart';

/// One participant in a split. `personId == null` is the user.
class SplitInput {
  const SplitInput({required this.personId, this.value = 0});
  final int? personId;

  /// Meaning depends on the method: ignored for equal, paise for amounts,
  /// a share count for shares, basis points (1% = 100) for percent.
  final int value;
}

class SplitResult {
  const SplitResult(this.shares, {this.error});

  /// personId (null = the user) → paise owed for this bill.
  final Map<int?, Paise> shares;

  /// Why the input doesn't add up, for the UI. Null when valid.
  final String? error;

  bool get isValid => error == null;
  Paise get mine => shares[null] ?? 0;
  Paise get others => shares.entries.where((e) => e.key != null).fold(0, (a, e) => a + e.value);
}

/// Splits [total] between [people]. Every result adds up to exactly [total]:
/// leftover paise from rounding go one each to participants in order, so
/// ₹100 ÷ 3 is ₹33.34 + ₹33.33 + ₹33.33.
SplitResult splitBill({required Paise total, required SplitMethod method, required List<SplitInput> people}) {
  if (people.isEmpty) return const SplitResult({}, error: 'Pick at least one person');
  if (total <= 0) return const SplitResult({}, error: 'Enter an amount');

  switch (method) {
    case SplitMethod.equal:
      return SplitResult(_byWeights(total, [for (final p in people) (p.personId, 1)]));

    case SplitMethod.shares:
      if (people.any((p) => p.value < 0)) return const SplitResult({}, error: 'Shares can\'t be negative');
      if (people.every((p) => p.value == 0)) return const SplitResult({}, error: 'Give someone at least one share');
      return SplitResult(_byWeights(total, [for (final p in people) (p.personId, p.value)]));

    case SplitMethod.percent:
      final sum = people.fold(0, (a, p) => a + p.value);
      if (sum != 10000) {
        final left = (10000 - sum) / 100;
        return SplitResult({}, error: left > 0 ? '${_pct(left)} left to assign' : '${_pct(-left)} too much');
      }
      return SplitResult(_byWeights(total, [for (final p in people) (p.personId, p.value)]));

    case SplitMethod.amounts:
      final sum = people.fold(0, (a, p) => a + p.value);
      if (sum != total) {
        final diff = total - sum;
        return SplitResult(
          {for (final p in people) p.personId: p.value},
          error: diff > 0 ? '${formatInr(diff)} left to assign' : '${formatInr(-diff)} more than the bill',
        );
      }
      return SplitResult({for (final p in people) p.personId: p.value});
  }
}

String _pct(double v) => v == v.roundToDouble() ? '${v.round()}%' : '${v.toStringAsFixed(2)}%';

/// Largest-remainder apportionment: floor each share, then hand out the
/// leftover paise in participant order.
Map<int?, Paise> _byWeights(Paise total, List<(int?, int)> weights) {
  final sum = weights.fold(0, (a, w) => a + w.$2);
  final out = <int?, Paise>{};
  var assigned = 0;
  for (final (id, w) in weights) {
    final share = total * w ~/ sum;
    out[id] = share;
    assigned += share;
  }
  var leftover = total - assigned;
  for (final (id, w) in weights) {
    if (leftover == 0) break;
    if (w == 0) continue;
    out[id] = out[id]! + 1;
    leftover--;
  }
  return out;
}
