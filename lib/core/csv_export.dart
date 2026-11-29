import 'package:intl/intl.dart';

import '../data/db/database.dart';
import 'categories.dart';
import 'insights.dart';

/// The ledger as a spreadsheet-friendly CSV (RFC 4180, UTF-8 with BOM so
/// Excel shows ₹ and Indian names correctly). Amounts are plain numbers.
/// [categories] names each row's category. The export carries the user's
/// own words, not the ids the database stores, because the file is for a
/// spreadsheet the user reads.
String transactionsCsv(List<Txn> rows, {CategorySet? categories}) {
  final cats = categories ?? CategorySet.builtIn;
  final date = DateFormat('yyyy-MM-dd');
  final time = DateFormat('HH:mm');
  String money(int paise) => (paise / 100).toStringAsFixed(2);
  String counted(Txn t) => switch (t.exclusion) {
        TxnExclusion.none => 'Yes',
        TxnExclusion.selfTransfer => 'No (own transfer)',
        TxnExclusion.cardBillPayment => 'No (card bill)',
        TxnExclusion.repayment => 'No (repayment)',
      };

  final out = StringBuffer('﻿')
    ..writeln(['Date', 'Time', 'Payee', 'Category', 'Type', 'Amount', 'Your share', 'Counted', 'Account', 'Source', 'Split', 'Reference'].map(_cell).join(','));
  for (final t in [...rows]..sort((a, b) => a.occurredAt.compareTo(b.occurredAt))) {
    out.writeln([
      date.format(t.occurredAt),
      time.format(t.occurredAt),
      t.payee,
      cats.byId(t.category).name,
      t.direction == TxnDirection.debit ? 'Spent' : 'Received',
      money(t.amountPaise),
      t.mySharePaise == null ? '' : money(t.mySharePaise!),
      counted(t),
      AccountRef.of(t).label,
      t.source == TxnSource.manual ? 'Cash entry' : 'Bank SMS',
      t.splitState == SplitState.split ? 'Yes' : '',
      t.refNo ?? '',
    ].map(_cell).join(','));
  }
  return out.toString();
}

/// Quotes when needed, and defuses cells a spreadsheet would run as a formula.
String _cell(String v) {
  var s = v;
  if (s.isNotEmpty && '=+-@'.contains(s[0]) && double.tryParse(s) == null) s = "'$s";
  final quote = s.contains(RegExp(r'[",\r\n]'));
  return quote ? '"${s.replaceAll('"', '""')}"' : s;
}
