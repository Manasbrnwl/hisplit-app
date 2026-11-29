import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../core/categories.dart';

part 'database.g.dart';

/// Where a transaction came from. SMS rows keep the raw message so the user
/// can always open "the SMS this came from".
enum TxnSource { sms, manual }

/// Money moving out of or into the user's accounts.
enum TxnDirection { debit, credit }

/// Rows that must not count as spending or income. `repayment`: a friend
/// paying the user back, which settles a balance instead.
enum TxnExclusion { none, selfTransfer, cardBillPayment, repayment }

/// Where a payment stands with splitting. `pending`: the user chose to split
/// it but hasn't picked people yet. `dismissed`: "keep as mine".
enum SplitState { none, pending, dismissed, split }

@DataClassName('Txn')
class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get amountPaise => integer()();
  TextColumn get direction => textEnum<TxnDirection>()();
  TextColumn get payee => text()();
  TextColumn get category => text().withDefault(const Constant('other'))();
  TextColumn get bank => text().nullable()(); // "HDFC"
  TextColumn get accountMask => text().nullable()(); // last digits, e.g. "4821"
  /// The other side's account digits when money moved between accounts.
  TextColumn get counterpartyMask => text().nullable()();
  TextColumn get vpa => text().nullable()(); // UPI ID of the other side
  TextColumn get refNo => text().nullable()();
  TextColumn get source => textEnum<TxnSource>()();
  TextColumn get smsSender => text().nullable()();
  TextColumn get rawSms => text().nullable()();
  /// Stable hash of sender + time + body; the same SMS is never stored twice.
  TextColumn get smsHash => text().nullable().unique()();
  TextColumn get exclusion => textEnum<TxnExclusion>().withDefault(Constant(TxnExclusion.none.name))();
  DateTimeColumn get occurredAt => dateTime()();
  /// Set once this payment has been split; the user's own spend is then
  /// their share, not the full amount.
  IntColumn get splitId => integer().nullable().references(Splits, #id)();
  TextColumn get splitState => textEnum<SplitState>().withDefault(Constant(SplitState.none.name))();
  /// After a split, the user's own share; spend totals use this instead of
  /// the full amount.
  IntColumn get mySharePaise => integer().nullable()();
  /// The user picked this category; parser upgrades must not change it.
  BoolColumn get categoryByUser => boolean().withDefault(const Constant(false))();
  /// The balance the same SMS reported ("Avl Bal 12,345.00"), when it did.
  /// The forecast needs a real balance, not a guess; see sms/balance_parser.dart.
  IntColumn get balanceAfterPaise => integer().nullable()();
}

/// Small key/value settings (daily budget, alert preferences).
class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Friends live only in this phone's ledger; they don't need the app.
class People extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get email => text().nullable()(); // for Gmail reminders
  TextColumn get upiId => text().nullable()(); // to match incoming repayments
  TextColumn get phone => text().nullable()();
}

class Groups extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()(); // "Goa Trip", "Flat 3B"
}

class GroupMembers extends Table {
  IntColumn get groupId => integer().references(Groups, #id)();
  IntColumn get personId => integer().references(People, #id)();

  @override
  Set<Column> get primaryKey => {groupId, personId};
}

enum SplitMethod { equal, amounts, shares, percent }

class Splits extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get groupId => integer().nullable().references(Groups, #id)();
  /// Who paid the bill. Null: the user.
  IntColumn get payerPersonId => integer().nullable().references(People, #id)();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get method => textEnum<SplitMethod>()();
  IntColumn get totalPaise => integer()();
  IntColumn get mySharePaise => integer()();
  DateTimeColumn get createdAt => dateTime()();
}

/// What each other person owes for one split.
class SplitShares extends Table {
  IntColumn get splitId => integer().references(Splits, #id)();
  IntColumn get personId => integer().references(People, #id)();
  IntColumn get amountPaise => integer()();

  @override
  Set<Column> get primaryKey => {splitId, personId};
}

/// Repayments, recorded manually or auto-matched from an incoming UPI SMS.
class Settlements extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get personId => integer().references(People, #id)();
  /// Positive: they paid the user. Negative: the user paid them.
  IntColumn get amountPaise => integer()();
  IntColumn get matchedTxnId => integer().nullable().references(Transactions, #id)();
  DateTimeColumn get settledAt => dateTime()();
}

/// Where a bill stands. `dismissed`: "not a bill" (a misread SMS).
enum BillStatus { due, paid, dismissed }

/// How a bill the user added comes back. SMS bills don't repeat: each
/// reminder SMS makes its own row.
enum BillRepeat { none, monthly, yearly }

@DataClassName('Bill')
class Bills extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get kind => text()(); // BillKind name
  TextColumn get title => text()();
  IntColumn get amountPaise => integer()();
  IntColumn get minDuePaise => integer().nullable()();
  DateTimeColumn get dueDate => dateTime()();
  TextColumn get ref => text().nullable()(); // card or policy last digits
  /// kind|amount|date: the insurer's and the broker's SMS about one premium share it.
  TextColumn get dedupeKey => text().unique()();
  TextColumn get rawSms => text().nullable()();
  TextColumn get smsSender => text().nullable()();
  DateTimeColumn get noticedAt => dateTime()();
  TextColumn get status => textEnum<BillStatus>().withDefault(Constant(BillStatus.due.name))();
  IntColumn get paidTxnId => integer().nullable()();
  TextColumn get repeat => textEnum<BillRepeat>().withDefault(Constant(BillRepeat.none.name))();
  BoolColumn get manual => boolean().withDefault(const Constant(false))();
}

class Reminders extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get personId => integer().references(People, #id)();
  IntColumn get amountPaise => integer()();
  TextColumn get channel => text()(); // "gmail" | "share"
  DateTimeColumn get sentAt => dateTime()();
}

/// A category limit for one calendar month. Hisplit proposes every limit from
/// the user's own history, so the plan exists before anyone types anything;
/// `userSet` marks the ones the user has since made their own.
@DataClassName('EnvelopeRow') // `Envelope` is the computed type in core/envelopes.dart
class Envelopes extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get category => text()(); // SpendCategory.name
  TextColumn get month => text()(); // "2026-11"
  IntColumn get limitPaise => integer()();
  BoolColumn get userSet => boolean().withDefault(const Constant(false))();

  @override
  List<Set<Column>> get uniqueKeys => [
        {category, month},
      ];
}

/// A savings goal. Soft by design: Hisplit never moves money, so a goal is a
/// claim on the plan, not a transfer.
@DataClassName('Goal')
class Goals extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  IntColumn get targetPaise => integer()();
  DateTimeColumn get targetDate => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get archivedAt => dateTime().nullable()();
}

/// Money the user has put towards a goal. `txnId` is set when the deposit was
/// confirmed against a real self-transfer rather than entered by hand.
class GoalDeposits extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get goalId => integer().references(Goals, #id)();
  IntColumn get amountPaise => integer()();
  DateTimeColumn get at => dateTime()();
  IntColumn get txnId => integer().nullable().references(Transactions, #id)();
}

/// One calendar month's plan. `closedAt` is stamped by the month-end wrap.
class MonthPlans extends Table {
  TextColumn get month => text()(); // "2026-11"
  IntColumn get expectedIncomePaise => integer().withDefault(const Constant(0))();
  DateTimeColumn get closedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {month};
}

/// A spending category the user owns.
///
/// The nine built-ins are seeded here on migration keeping their own ids, so
/// every transaction, envelope and learned merchant already points at the
/// right row and nothing had to be rewritten. A rename changes [name] and
/// never [id], which is why a rename needs no migration either.
@DataClassName('CategoryRow') // `Category` is the model in core/categories.dart
class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get mark => text()();
  TextColumn get swatchId => text()();
  BoolColumn get builtIn => boolean().withDefault(const Constant(false))();
  DateTimeColumn get archivedAt => dateTime().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [
  Transactions,
  Categories,
  People,
  Groups,
  GroupMembers,
  Splits,
  SplitShares,
  Settlements,
  Reminders,
  AppSettings,
  Bills,
  Envelopes,
  Goals,
  GoalDeposits,
  MonthPlans,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? driftDatabase(name: 'hisplit'));

  @override
  int get schemaVersion => currentSchema;
  static const currentSchema = 7;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(transactions, transactions.splitState);
            await m.createTable(appSettings);
          }
          if (from < 3) {
            await m.addColumn(transactions, transactions.mySharePaise);
            await m.addColumn(splits, splits.payerPersonId);
            await m.addColumn(splits, splits.title);
          }
          if (from < 4) await m.addColumn(transactions, transactions.categoryByUser);
          if (from < 5) await m.createTable(bills);
          if (from < 6) {
            await m.addColumn(transactions, transactions.balanceAfterPaise);
            await m.createTable(envelopes);
            await m.createTable(goals);
            await m.createTable(goalDeposits);
            await m.createTable(monthPlans);
          }
          if (from < 7) await m.createTable(categories);
        },
        beforeOpen: (details) async {
          // Seeding runs on every open rather than only on create, and only
          // inserts ids that are missing. That makes one piece of code serve
          // a fresh install, an upgrade from v6, and a backup restored from a
          // database written before categories were rows. Archiving never
          // deletes a row, so a built-in the user archived is not resurrected.
          await _seedBuiltInCategories();
        },
      );

  Future<void> _seedBuiltInCategories() async {
    final have = (await select(categories).get()).map((r) => r.id).toSet();
    final missing = [
      for (final c in CategorySet.builtIn.all)
        if (!have.contains(c.id))
          CategoriesCompanion.insert(
            id: c.id,
            name: c.name,
            mark: c.mark,
            swatchId: c.swatchId,
            builtIn: const Value(true),
            sortOrder: Value(c.sortOrder),
          ),
    ];
    if (missing.isEmpty) return;
    await batch((b) => b.insertAll(categories, missing));
  }
}

extension TxnSpend on Txn {
  /// What this row costs the user: their share once split, else the amount.
  int get effectivePaise => mySharePaise ?? amountPaise;
}
