import 'money.dart';

/// A split as the balance maths needs it.
class SplitFact {
  const SplitFact({required this.payerPersonId, required this.myShare, required this.othersShares});

  /// Null when the user paid.
  final int? payerPersonId;
  final Paise myShare;

  /// personId → what that person owes for this bill.
  final Map<int, Paise> othersShares;
}

/// A repayment. Positive: they paid the user. Negative: the user paid them.
class SettlementFact {
  const SettlementFact({required this.personId, required this.amount});
  final int personId;
  final Paise amount;
}

/// Net balance per person. Positive: they owe the user. Negative: the user
/// owes them. Only what involves the user counts: when a friend paid, the
/// other friends' shares are between them and that friend.
Map<int, Paise> computeBalances(Iterable<SplitFact> splits, Iterable<SettlementFact> settlements) {
  final b = <int, Paise>{};
  for (final s in splits) {
    if (s.payerPersonId == null) {
      s.othersShares.forEach((person, amount) => b[person] = (b[person] ?? 0) + amount);
    } else {
      b[s.payerPersonId!] = (b[s.payerPersonId!] ?? 0) - s.myShare;
    }
  }
  for (final st in settlements) {
    b[st.personId] = (b[st.personId] ?? 0) - st.amount;
  }
  return b;
}
