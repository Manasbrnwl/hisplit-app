import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/categories.dart';
import 'package:hisplit/core/csv_export.dart';
import 'package:hisplit/core/money.dart';
import 'package:hisplit/data/db/database.dart';

Txn _t(int id, String payee, int rs, {TxnDirection dir = TxnDirection.debit, TxnExclusion ex = TxnExclusion.none, int? share, TxnSource src = TxnSource.sms}) => Txn(
      id: id,
      amountPaise: rupees(rs),
      direction: dir,
      payee: payee,
      category: SpendCategory.food.name,
      source: src,
      bank: src == TxnSource.sms ? 'PNB' : null,
      accountMask: src == TxnSource.sms ? '6150' : null,
      exclusion: ex,
      occurredAt: DateTime(2026, 10, 24, 9, id),
      splitState: share == null ? SplitState.none : SplitState.split,
      mySharePaise: share == null ? null : rupees(share),
      categoryByUser: false,
      refNo: id == 1 ? '429812345678' : null,
    );

void main() {
  test('header, rows oldest first, plain numbers, BOM', () {
    final csv = transactionsCsv([_t(2, 'Cash', 50, src: TxnSource.manual), _t(1, 'Rose Dining', 2400, share: 600)]);
    final lines = csv.trimRight().split('\n'); // trim() would also strip the BOM
    expect(csv.startsWith('﻿'), isTrue);
    expect(lines.first, '﻿Date,Time,Payee,Category,Type,Amount,Your share,Counted,Account,Source,Split,Reference');
    expect(lines[1], '2026-10-24,09:01,Rose Dining,Food & dining,Spent,2400.00,600.00,Yes,PNB ••6150,Bank SMS,Yes,429812345678');
    expect(lines[2], '2026-10-24,09:02,Cash,Food & dining,Spent,50.00,,Yes,Cash,Cash entry,,');
  });

  test('quotes commas and quotes, defuses formulas', () {
    final csv = transactionsCsv([_t(1, 'Smith, "Bob"', 10), _t(2, '=HYPERLINK("x")', 10), _t(3, 'Self', 10, ex: TxnExclusion.selfTransfer)]);
    expect(csv, contains('"Smith, ""Bob"""'));
    expect(csv, contains('"\'=HYPERLINK(""x"")"'));
    expect(csv, contains('No (own transfer)'));
  });
}
