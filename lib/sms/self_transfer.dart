import 'package:flutter/foundation.dart';

import '../core/money.dart';
import '../data/db/database.dart';

/// The fields the self-transfer rules need, decoupled from Drift rows so the
/// rules stay unit-testable.
@immutable
class TransferCandidate {
  const TransferCandidate({
    required this.id,
    required this.amount,
    required this.direction,
    required this.at,
    this.accountMask,
    this.counterpartyMask,
    this.ownAccountHint = false,
  });

  final int id;
  final Paise amount;
  final TxnDirection direction;
  final DateTime at;
  final String? accountMask;
  final String? counterpartyMask;
  final bool ownAccountHint;
}

/// Returns the ids that are money moving between the user's own accounts and
/// must not count as spending or income.
///
/// 1. The SMS says so ("own a/c", "self transfer").
/// 2. A debit names a destination account the user owns (seen as the source
///    account of any other SMS).
/// 3. A debit from one of the user's accounts and a credit of the exact same
///    amount into a *different* one of their accounts within [window].
Set<int> findSelfTransfers(List<TransferCandidate> txns, {Duration window = const Duration(minutes: 15)}) {
  final ownMasks = {for (final t in txns) if (t.accountMask != null) t.accountMask!};
  final result = <int>{};

  for (final t in txns) {
    if (t.ownAccountHint) result.add(t.id);
    if (t.direction == TxnDirection.debit && t.counterpartyMask != null && ownMasks.contains(t.counterpartyMask)) {
      result.add(t.id);
    }
  }

  final debits = txns.where((t) => t.direction == TxnDirection.debit && t.accountMask != null && !result.contains(t.id));
  final credits = txns.where((t) => t.direction == TxnDirection.credit && t.accountMask != null).toList();
  final usedCredits = <int>{};
  for (final d in debits) {
    for (final c in credits) {
      if (usedCredits.contains(c.id) || result.contains(c.id)) continue;
      if (c.amount != d.amount || c.accountMask == d.accountMask) continue;
      if (c.at.difference(d.at).abs() > window) continue;
      result..add(d.id)..add(c.id);
      usedCredits.add(c.id);
      break;
    }
  }
  return result;
}
