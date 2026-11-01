import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/data/db/database.dart';
import 'package:hisplit/data/ledger_repository.dart';
import 'package:hisplit/sms/sms_channel.dart';

// The live receiver keeps the SMS PDU timestamp; the inbox keeps when the
// system stored it. They differ by seconds, which used to be enough to store
// the same payment twice.
const _body =
    'Rs.1,578.06 spent on your SBI Credit Card ending 7042 at SSFillingStationUoP on 31/10/26. Trxn. not done by you? Report at https://sbicard.com/Dispute';
const _sender = 'JD-SBICRD-S';

void main() {
  late AppDatabase db;
  late LedgerRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = LedgerRepository(db);
  });

  tearDown(() => db.close());

  Future<int> rowCount() async => (await db.select(db.transactions).get()).length;

  test('the same message at a slightly different timestamp is stored once', () async {
    final at = DateTime(2026, 10, 31, 14, 30, 0);
    await repo.ingest([RawSms(sender: _sender, body: _body, at: at)]);
    expect(await rowCount(), 1);

    // Re-read from the inbox, timestamped 4 seconds later.
    await repo.ingest([RawSms(sender: _sender, body: _body, at: at.add(const Duration(seconds: 4)))]);
    expect(await rowCount(), 1, reason: 'a re-import must not duplicate a payment');
  });

  test('an identical message far later is a separate payment', () async {
    final at = DateTime(2026, 10, 31, 14, 30, 0);
    await repo.ingest([RawSms(sender: _sender, body: _body, at: at)]);
    await repo.ingest([RawSms(sender: _sender, body: _body, at: at.add(const Duration(hours: 3)))]);
    expect(await rowCount(), 2, reason: 'two real payments must both survive');
  });

  test('removeDuplicates clears what an older build already stored twice', () async {
    final at = DateTime(2026, 10, 31, 14, 30, 0);
    // Insert both copies directly, as the buggy build would have.
    for (final t in [at, at.add(const Duration(seconds: 4))]) {
      await db.into(db.transactions).insert(TransactionsCompanion.insert(
            amountPaise: 157806,
            direction: TxnDirection.debit,
            payee: 'SSFillingStationUoP',
            source: TxnSource.sms,
            smsSender: const Value(_sender),
            rawSms: const Value(_body),
            smsHash: Value('hash-${t.millisecondsSinceEpoch}'),
            occurredAt: t,
          ));
    }
    expect(await rowCount(), 2);
    expect(await repo.removeDuplicates(), 1);
    expect(await rowCount(), 1);
  });

  test('a duplicate the user has edited is kept, never silently deleted', () async {
    final at = DateTime(2026, 10, 31, 14, 30, 0);
    for (final (t, byUser) in [(at, false), (at.add(const Duration(seconds: 4)), true)]) {
      await db.into(db.transactions).insert(TransactionsCompanion.insert(
            amountPaise: 157806,
            direction: TxnDirection.debit,
            payee: 'SSFillingStationUoP',
            source: TxnSource.sms,
            smsSender: const Value(_sender),
            rawSms: const Value(_body),
            smsHash: Value('hash-${t.millisecondsSinceEpoch}'),
            occurredAt: t,
            categoryByUser: Value(byUser),
          ));
    }
    expect(await repo.removeDuplicates(), 0);
    expect(await rowCount(), 2);
  });
}
