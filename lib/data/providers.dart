import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../sms/sample_sms.dart';
import '../sms/sms_channel.dart';
import 'db/database.dart';
import 'ledger_repository.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final smsChannelProvider = Provider<SmsChannel>((ref) => const SmsChannel());

final ledgerRepositoryProvider = Provider<LedgerRepository>((ref) => LedgerRepository(ref.watch(databaseProvider)));

/// Every transaction in the calendar month containing [month], newest first.
final monthLedgerProvider = StreamProvider.family<List<Txn>, DateTime>((ref, month) {
  final from = DateTime(month.year, month.month);
  final to = DateTime(month.year, month.month + 1);
  return ref.watch(ledgerRepositoryProvider).watchRange(from, to);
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

  SmsChannel get _channel => ref.read(smsChannelProvider);
  LedgerRepository get _repo => ref.read(ledgerRepositoryProvider);

  @override
  SmsSyncState build() {
    ref.onDispose(() => _live?.cancel());
    Future.microtask(_start);
    return const SmsSyncState();
  }

  Future<void> _start() async {
    if (!_channel.isSupported) {
      state = state.copyWith(access: SmsAccess.unsupported);
      return;
    }
    final granted = await _channel.hasPermission();
    state = state.copyWith(access: granted ? SmsAccess.granted : SmsAccess.notGranted);
    if (granted) await _listen();
  }

  Future<void> _listen() async {
    await _repo.ingest(await _channel.drainPending());
    _live ??= _channel.incoming().listen((m) => _repo.ingest([m]));
  }

  /// Ask for permission, then import the last 90 days of bank messages.
  Future<int?> enableAndImport() async {
    final granted = await _channel.requestPermission();
    state = state.copyWith(access: granted ? SmsAccess.granted : SmsAccess.notGranted);
    if (!granted) return null;
    state = state.copyWith(importing: true);
    try {
      final inbox = await _channel.readInbox(since: DateTime.now().subtract(const Duration(days: 90)));
      final added = await _repo.ingest(inbox);
      await _listen();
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
    final added = await _repo.ingest(sampleSms(DateTime.now()));
    state = state.copyWith(lastImported: added);
    return added;
  }
}

final smsSyncProvider = NotifierProvider<SmsSyncController, SmsSyncState>(SmsSyncController.new);
