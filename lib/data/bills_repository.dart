import 'package:drift/drift.dart';

import '../core/bills.dart';
import '../core/money.dart';
import '../sms/sms_channel.dart';
import 'db/database.dart';

class BillsRepository {
  BillsRepository(this._db);
  final AppDatabase _db;

  /// Bills worth showing: anything due from 60 days ago on, newest-due last.
  Stream<List<Bill>> watch() {
    final from = DateTime.now().subtract(const Duration(days: 60));
    return (_db.select(_db.bills)
          ..where((b) => b.dueDate.isBiggerOrEqualValue(from) & b.status.equalsValue(BillStatus.dismissed).not())
          ..orderBy([(b) => OrderingTerm.asc(b.dueDate)]))
        .watch();
  }

  /// Stores payment reminders found among [messages]. Old ones are skipped,
  /// and one bill announced by two senders is kept once.
  Future<int> ingest(List<RawSms> messages) async {
    var added = 0;
    final cutoff = DateTime.now().subtract(const Duration(days: 45));
    await _db.transaction(() async {
      // Bills first, then confirmations, so a receipt can settle a bill from the same batch.
      for (final m in [...messages]..sort((a, b) => a.at.compareTo(b.at))) {
        final p = BillParser.parse(m.sender, m.body, received: m.at);
        if (p == null || p.due.isBefore(cutoff)) continue;
        final existing = await (_db.select(_db.bills)..where((b) => b.dedupeKey.equals(p.key))).getSingleOrNull();
        if (existing != null) {
          if (ParsedBill.specificity(p.kind) > ParsedBill.specificity(BillKind.fromId(existing.kind))) {
            await (_db.update(_db.bills)..where((b) => b.id.equals(existing.id)))
                .write(BillsCompanion(kind: Value(p.kind.name), title: Value(p.title), ref: Value(p.ref ?? existing.ref)));
          }
          continue;
        }
        final id = await _db.into(_db.bills).insert(
              BillsCompanion.insert(
                kind: p.kind.name,
                title: p.title,
                amountPaise: p.amount,
                minDuePaise: Value(p.minDue),
                dueDate: p.due,
                ref: Value(p.ref),
                dedupeKey: p.key,
                rawSms: Value(m.body),
                smsSender: Value(m.sender),
                noticedAt: m.at,
              ),
              mode: InsertMode.insertOrIgnore,
            );
        if (id > 0) added++;
      }
      for (final m in messages) {
        final paid = BillParser.paidAmount(m.body);
        if (paid == null) continue;
        // The open bill of that amount due closest to the receipt, within ten days.
        final candidates = await (_db.select(_db.bills)
              ..where((b) =>
                  b.status.equalsValue(BillStatus.due) &
                  b.amountPaise.isBetweenValues(paid - 100, paid + 100) &
                  b.dueDate.isBetweenValues(m.at.subtract(const Duration(days: 10)), m.at.add(const Duration(days: 10)))))
            .get();
        if (candidates.isEmpty) continue;
        candidates.sort((a, b) => a.dueDate.difference(m.at).abs().compareTo(b.dueDate.difference(m.at).abs()));
        await (_db.update(_db.bills)..where((b) => b.id.equals(candidates.first.id))).write(const BillsCompanion(status: Value(BillStatus.paid)));
      }
    });
    return added;
  }

  /// SMS-found bills are rebuilt from the inbox (after a parser change);
  /// bills the user added stay.
  Future<void> clearFromSms() => (_db.delete(_db.bills)..where((b) => b.manual.equals(false))).go();

  /// Marks bills paid when a matching payment is in the ledger.
  Future<void> reconcile() async {
    final open = await (_db.select(_db.bills)
          ..where((b) => b.status.equalsValue(BillStatus.due) & b.dueDate.isBiggerOrEqualValue(DateTime.now().subtract(const Duration(days: 60)))))
        .get();
    if (open.isEmpty) return;
    final since = open.map((b) => b.noticedAt).reduce((a, b) => a.isBefore(b) ? a : b).subtract(const Duration(days: 2));
    final rows = await (_db.select(_db.transactions)..where((t) => t.occurredAt.isBiggerOrEqualValue(since))).get();
    final payments = [
      for (final t in rows)
        PaymentRef(
          id: t.id,
          amount: t.amountPaise,
          at: t.occurredAt,
          isCardBill: t.exclusion == TxnExclusion.cardBillPayment,
          isDebit: t.direction == TxnDirection.debit,
        ),
    ];
    final taken = {
      for (final b in await (_db.select(_db.bills)..where((b) => b.paidTxnId.isNotNull())).get()) b.paidTxnId!,
    };
    for (final b in open) {
      final id = findPayment(
        kind: BillKind.fromId(b.kind),
        amount: b.amountPaise,
        minDue: b.minDuePaise,
        due: b.dueDate,
        noticed: b.noticedAt,
        payments: payments,
        taken: taken,
      );
      if (id == null) continue;
      taken.add(id);
      await _setPaid(b, paidTxnId: id);
    }
  }

  Future<void> markPaid(Bill b) => _setPaid(b);

  Future<void> markDue(Bill b) =>
      (_db.update(_db.bills)..where((x) => x.id.equals(b.id))).write(const BillsCompanion(status: Value(BillStatus.due), paidTxnId: Value(null)));

  /// "Not a bill": hidden for good, and not re-added from the same SMS.
  Future<void> dismiss(Bill b) =>
      (_db.update(_db.bills)..where((x) => x.id.equals(b.id))).write(const BillsCompanion(status: Value(BillStatus.dismissed)));

  Future<void> delete(Bill b) => (_db.delete(_db.bills)..where((x) => x.id.equals(b.id))).go();

  Future<void> addManual({required String title, required BillKind kind, required Paise amount, required DateTime due, required BillRepeat repeat}) =>
      _db.into(_db.bills).insert(BillsCompanion.insert(
            kind: kind.name,
            title: title.trim(),
            amountPaise: amount,
            dueDate: DateTime(due.year, due.month, due.day),
            dedupeKey: 'manual|${DateTime.now().microsecondsSinceEpoch}',
            noticedAt: DateTime.now(),
            repeat: Value(repeat),
            manual: const Value(true),
          ));

  Future<void> _setPaid(Bill b, {int? paidTxnId}) => _db.transaction(() async {
        await (_db.update(_db.bills)..where((x) => x.id.equals(b.id)))
            .write(BillsCompanion(status: const Value(BillStatus.paid), paidTxnId: Value(paidTxnId)));
        // A repeating bill the user added comes back for its next date.
        final next = nextDue(b.dueDate, b.repeat);
        if (b.manual && next != null) {
          await _db.into(_db.bills).insert(
                BillsCompanion.insert(
                  kind: b.kind,
                  title: b.title,
                  amountPaise: b.amountPaise,
                  dueDate: next,
                  dedupeKey: 'manual|${DateTime.now().microsecondsSinceEpoch}',
                  noticedAt: DateTime.now(),
                  repeat: Value(b.repeat),
                  manual: const Value(true),
                ),
                mode: InsertMode.insertOrIgnore,
              );
        }
      });
}

/// The next date for a repeating bill; the 31st falls back to the month's last day.
DateTime? nextDue(DateTime due, BillRepeat repeat) {
  DateTime clamp(int y, int m, int d) {
    final last = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, d > last ? last : d);
  }

  return switch (repeat) {
    BillRepeat.none => null,
    BillRepeat.monthly => clamp(due.year, due.month + 1, due.day),
    BillRepeat.yearly => clamp(due.year + 1, due.month, due.day),
  };
}
