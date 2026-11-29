import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../core/insights.dart';
import '../core/today.dart';
import '../platform/alerts_channel.dart';
import '../platform/drive_backup.dart';
import '../platform/gmail_sender.dart';
import '../sms/sample_sms.dart';
import '../sms/sms_channel.dart';
import 'bills_repository.dart';
import 'learning_repository.dart';
import 'db/database.dart';
import 'ledger_repository.dart';
import 'settings_repository.dart';
import 'splits_repository.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final smsChannelProvider = Provider<SmsChannel>((ref) => const SmsChannel());
final alertsChannelProvider = Provider<AlertsChannel>((ref) => const AlertsChannel());

final ledgerRepositoryProvider = Provider<LedgerRepository>((ref) => LedgerRepository(ref.watch(databaseProvider)));
final settingsRepositoryProvider = Provider<SettingsRepository>((ref) => SettingsRepository(ref.watch(databaseProvider)));

final settingsProvider = StreamProvider<AlertSettings>((ref) => ref.watch(settingsRepositoryProvider).watch());

final learningRepositoryProvider = Provider<LearningRepository>(
  (ref) => LearningRepository(ref.watch(databaseProvider), ref.watch(settingsRepositoryProvider), ref.watch(ledgerRepositoryProvider)),
);
final learningStatsProvider = StreamProvider<LearningStats>((ref) => ref.watch(learningRepositoryProvider).watchStats());

final billsRepositoryProvider = Provider<BillsRepository>((ref) => BillsRepository(ref.watch(databaseProvider)));
final billsProvider = StreamProvider<List<Bill>>((ref) => ref.watch(billsRepositoryProvider).watch());

final splitsRepositoryProvider = Provider<SplitsRepository>((ref) => SplitsRepository(ref.watch(databaseProvider)));
final peopleProvider = StreamProvider<List<PeopleData>>((ref) => ref.watch(splitsRepositoryProvider).watchPeople());
final groupsProvider = StreamProvider<List<GroupWithMembers>>((ref) => ref.watch(splitsRepositoryProvider).watchGroups());

/// Every split and its shares. The group screen works out its own totals
/// from these rather than asking for a figure per period, so changing the
/// period is instant and cannot disagree with the list under it.
final splitsAndSharesProvider = StreamProvider<(List<Split>, List<SplitShare>)>(
  (ref) => ref.watch(splitsRepositoryProvider).watchSplitsAndShares(),
);

/// personId → what they owe the user (negative: the user owes them).
final balancesProvider = StreamProvider<Map<int, int>>((ref) => ref.watch(splitsRepositoryProvider).watchBalances());
final personHistoryProvider = StreamProvider.family<List<HistoryEntry>, int>((ref, id) => ref.watch(splitsRepositoryProvider).watchHistory(id));
final lastRemindedProvider = StreamProvider<Map<int, DateTime>>((ref) => ref.watch(splitsRepositoryProvider).watchLastReminded());

/// The user's own UPI ID, used for pay links in reminders.
const myUpiIdKey = 'my_upi_id';
final myUpiIdProvider = StreamProvider<String?>((ref) => ref.watch(settingsRepositoryProvider).watchValue(myUpiIdKey));

/// One Google sign-in for Gmail reminders and Drive backup. No scopes up
/// front: each feature asks for its own the first time it's used.
final googleSignInProvider = Provider<GoogleSignIn>((ref) => GoogleSignIn());
final gmailSenderProvider = Provider<GmailSender>((ref) => GmailSender(ref.watch(googleSignInProvider)));
final driveBackupProvider = Provider<DriveBackup>((ref) => DriveBackup(ref.watch(googleSignInProvider)));

/// The Google account reminders go out from, if one is connected.
class GmailAccountController extends AsyncNotifier<GoogleSignInAccount?> {
  @override
  Future<GoogleSignInAccount?> build() => ref.read(gmailSenderProvider).restore();

  /// Null if the user backed out. Throws [GmailException] with a readable message.
  Future<GoogleSignInAccount?> connect() async {
    final account = await ref.read(gmailSenderProvider).connect();
    if (account != null) state = AsyncData(account);
    return account;
  }

  Future<void> disconnect() async {
    await ref.read(gmailSenderProvider).disconnect();
    state = const AsyncData(null);
  }
}

final gmailAccountProvider = AsyncNotifierProvider<GmailAccountController, GoogleSignInAccount?>(GmailAccountController.new);

/// Every transaction in the calendar month containing [month], newest first.
final monthLedgerProvider = StreamProvider.family<List<Txn>, DateTime>((ref, month) {
  final from = DateTime(month.year, month.month);
  final to = DateTime(month.year, month.month + 1);
  return ref.watch(ledgerRepositoryProvider).watchRange(from, to);
});

/// Rows for an Insights period, plus the earlier stretch it is compared with.
final insightsRowsProvider = StreamProvider.family<List<Txn>, InsightsPeriod>((ref, period) {
  final now = DateTime.now();
  final from = period.previous(now)?.$1 ?? period.start(now);
  return ref.watch(ledgerRepositoryProvider).watchRange(from, DateTime(now.year, now.month, now.day + 1));
});

/// Today's rows. Re-keyed by date so the day rolls over at midnight on rebuild.
final todayLedgerProvider = StreamProvider<List<Txn>>((ref) {
  final now = DateTime.now();
  final from = DateTime(now.year, now.month, now.day);
  return ref.watch(ledgerRepositoryProvider).watchRange(from, from.add(const Duration(days: 1)));
});

final todaySummaryProvider = Provider<AsyncValue<TodaySummary>>((ref) {
  final rows = ref.watch(todayLedgerProvider);
  final settings = ref.watch(settingsProvider);
  if (rows.hasError) return AsyncValue.error(rows.error!, rows.stackTrace ?? StackTrace.current);
  if (!rows.hasValue || !settings.hasValue) return const AsyncValue.loading();
  return AsyncValue.data(TodaySummary.compute(today: rows.value!, budget: settings.value!.dailyBudget));
});

enum SmsAccess { unknown, unsupported, notGranted, granted }

@immutable
class SmsSyncState {
  const SmsSyncState({this.access = SmsAccess.unknown, this.importing = false, this.lastImported});
  final SmsAccess access;
  final bool importing;
  final int? lastImported; // shown once after the first import

  SmsSyncState copyWith({SmsAccess? access, bool? importing, int? lastImported}) =>
      SmsSyncState(access: access ?? this.access, importing: importing ?? this.importing, lastImported: lastImported ?? this.lastImported);
}

/// Owns SMS permission, the first 90-day import, draining messages that
/// arrived while the app was closed, and the live stream while it is open.
class SmsSyncController extends Notifier<SmsSyncState> {
  StreamSubscription<RawSms>? _live;
  final _newDebits = StreamController<Txn>.broadcast();
  final _autoSettled = StreamController<AutoSettlement>.broadcast();

  /// Debits that arrived live while the app is open, for the in-app popup.
  Stream<Txn> get newDebits => _newDebits.stream;

  /// Repayments matched to a friend automatically, so the UI can say so.
  Stream<AutoSettlement> get autoSettled => _autoSettled.stream;

  SmsChannel get _channel => ref.read(smsChannelProvider);
  LedgerRepository get _repo => ref.read(ledgerRepositoryProvider);

  @override
  SmsSyncState build() {
    ref.onDispose(() {
      _live?.cancel();
      _newDebits.close();
      _autoSettled.close();
    });
    Future.microtask(_start);
    return const SmsSyncState();
  }

  Future<void> _start() async {
    await _reparseIfParserChanged();
    if (!_channel.isSupported) {
      state = state.copyWith(access: SmsAccess.unsupported);
      return;
    }
    final granted = await _channel.hasPermission();
    state = state.copyWith(access: granted ? SmsAccess.granted : SmsAccess.notGranted);
    if (granted) await _scanForBillsOnce();
    if (granted) await _dedupeOnce();
    if (granted) await _recoverBuriedOnce();
    if (granted) await _listen();
  }

  /// One-off repair: an earlier build's inbox re-import stored a second copy
  /// of every message that had also arrived live, because the two paths
  /// timestamped it differently. Runs once, then never again.
  Future<void> _dedupeOnce() async {
    final settings = ref.read(settingsRepositoryProvider);
    if (await settings.watchValue(_dedupedKey).first == '1') return;
    try {
      await _repo.removeDuplicates();
    } finally {
      await settings.setValue(_dedupedKey, '1');
    }
  }

  /// Once per parser upgrade, fix rows stored by an older parser.
  Future<void> _reparseIfParserChanged() async {
    final settings = ref.read(settingsRepositoryProvider);
    final stored = int.tryParse(await settings.watchValue(_parserVersionKey).first ?? '') ?? 1;
    if (stored >= LedgerRepository.parserVersion) return;
    try {
      await _repo.reparseStored(learner: await ref.read(learningRepositoryProvider).load());
    } finally {
      await settings.setValue(_parserVersionKey, '${LedgerRepository.parserVersion}');
    }
  }

  static const _parserVersionKey = 'parser_version';
  static const _dedupedKey = 'deduped_v1';
  static const _unburiedKey = 'unburied_skips_v1';
  static const _billsScannedKey = 'bills_scanned_v2'; // v2: receipts settle bills, kind-agnostic de-dupe

  /// Bills arrived before this version existed: read the last 45 days once.
  Future<void> _scanForBillsOnce() async {
    final settings = ref.read(settingsRepositoryProvider);
    if (await settings.watchValue(_billsScannedKey).first == '1') return;
    try {
      final inbox = await _channel.readInbox(since: DateTime.now().subtract(const Duration(days: 45)));
      final bills = ref.read(billsRepositoryProvider);
      await bills.clearFromSms();
      await bills.ingest(inbox);
      await bills.reconcile();
      await settings.setValue(_billsScannedKey, '1');
    } catch (_) {
      // Try again next launch.
    }
  }

  /// One-off repair: a "not a payment" used to be filed under a key so broad
  /// that it matched every message of that shape, so a single skip taught on
  /// one bank message silently dropped every later payment from that bank.
  /// Those payments were never stored, so the fix alone does not bring them
  /// back: the inbox has to be read again. Deduplication makes that safe.
  Future<void> _recoverBuriedOnce() async {
    final settings = ref.read(settingsRepositoryProvider);
    if (await settings.watchValue(_unburiedKey).first == '1') return;
    try {
      await reimportInbox();
    } finally {
      await settings.setValue(_unburiedKey, '1');
    }
  }

  /// Store messages, then settle any repayments among them.
  Future<List<int>> _ingest(List<RawSms> messages) async {
    final ids = await _repo.ingest(messages, learner: await ref.read(learningRepositoryProvider).load());
    // Payment reminders become upcoming bills; new payments may settle them.
    final bills = ref.read(billsRepositoryProvider);
    await bills.ingest(messages);
    await bills.reconcile();
    for (final m in await ref.read(splitsRepositoryProvider).reconcileCredits(ids)) {
      _autoSettled.add(m);
    }
    return ids;
  }

  /// Ingest anything queued while the app was closed. Safe to call often.
  Future<void> drain() async {
    if (state.access == SmsAccess.granted) await _ingest(await _channel.drainPending());
    await applyPopupDecisions();
  }

  /// Writes the choices made on the native popup or its notification while
  /// the app was closed. Native cannot touch the ledger, so it parks them
  /// and they land here — after the ingest, so the row they refer to exists.
  Future<int> applyPopupDecisions() async {
    final decisions = await ref.read(alertsChannelProvider).takeDecisions();
    if (decisions.isEmpty) return 0;
    var applied = 0;
    for (final d in decisions) {
      final txn = await _repo.findBySms(d.sender, d.at);
      if (txn == null) continue; // the message never parsed into a payment
      final category = d.category;
      if (category != null) {
        // The user chose it by hand, so a later parser upgrade must not
        // overwrite it — the same contract as editing it in the app.
        await _repo.setCategory(txn.id, category);
      }
      if (d.keepAsMine) await _repo.setSplitState(txn.id, SplitState.dismissed);
      applied++;
    }
    return applied;
  }

  Future<void> _listen() async {
    await _ingest(await _channel.drainPending());
    _live ??= _channel.incoming().listen((m) async {
      final rows = await _repo.byIds(await _ingest([m]));
      for (final t in rows) {
        if (t.direction == TxnDirection.debit && t.exclusion == TxnExclusion.none) _newDebits.add(t);
      }
    });
  }

  /// Ask for permission, then import the last 90 days of bank messages.
  Future<int?> enableAndImport() async {
    final granted = await _channel.requestPermission();
    state = state.copyWith(access: granted ? SmsAccess.granted : SmsAccess.notGranted);
    if (!granted) return null;
    state = state.copyWith(importing: true);
    try {
      final inbox = await _channel.readInbox(since: DateTime.now().subtract(const Duration(days: 90)));
      final added = (await _ingest(inbox)).length;
      await _listen();
      state = state.copyWith(importing: false, lastImported: added);
      return added;
    } catch (_) {
      state = state.copyWith(importing: false);
      rethrow;
    }
  }

  /// Re-reads the last 90 days of bank messages and adds anything the
  /// ledger is missing. Returns how many rows were added.
  ///
  /// Needed after a restore: the backup is from the day it was taken, so
  /// every payment since then is missing from the ledger even though the
  /// messages are still sitting in the phone's inbox. Safe to run at any
  /// time — rows are deduplicated on `smsHash`, so re-reading a message
  /// that is already stored adds nothing.
  Future<int> reimportInbox() async {
    if (state.access != SmsAccess.granted) return 0;
    state = state.copyWith(importing: true);
    try {
      final inbox = await _channel.readInbox(since: DateTime.now().subtract(const Duration(days: 90)));
      final added = (await _ingest(inbox)).length;
      // Clears any duplicate an earlier build's re-import left behind.
      await _repo.removeDuplicates();
      state = state.copyWith(importing: false, lastImported: added);
      return added;
    } catch (_) {
      state = state.copyWith(importing: false);
      rethrow;
    }
  }

  /// Debug builds only: fill the ledger without a phone or permission.
  Future<int> importSamples() async {
    assert(kDebugMode);
    final added = (await _ingest(sampleSms(DateTime.now()))).length;
    state = state.copyWith(lastImported: added);
    return added;
  }
}

final smsSyncProvider = NotifierProvider<SmsSyncController, SmsSyncState>(SmsSyncController.new);

@immutable
class AlertPermissions {
  const AlertPermissions({required this.overlay, required this.notifications, this.batteryUnrestricted = true, this.overlayBlockedAt});
  final bool overlay;
  final bool notifications;

  /// The popup was granted but the system refused to draw it anyway.
  final DateTime? overlayBlockedAt;
  bool get overlayBlocked => overlay && overlayBlockedAt != null;

  /// Nice to have, not required: SMS capture works either way, so it isn't in [all].
  final bool batteryUnrestricted;
  bool get all => overlay && notifications;
}

/// Re-read on resume: the overlay permission is granted in system Settings.
final alertPermissionsProvider = FutureProvider<AlertPermissions>((ref) async {
  final ch = ref.watch(alertsChannelProvider);
  if (!ch.isSupported) return const AlertPermissions(overlay: true, notifications: true);
  return AlertPermissions(
    overlay: await ch.canDrawOverlays(),
    notifications: await ch.notificationsAllowed(),
    batteryUnrestricted: await ch.batteryUnrestricted(),
    overlayBlockedAt: await ch.overlayBlockedAt(),
  );
});
