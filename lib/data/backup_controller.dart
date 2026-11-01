import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

import '../platform/drive_backup.dart';
import 'db/database.dart';
import 'providers.dart';

final backupControllerProvider = NotifierProvider<BackupController, BackupState>(BackupController.new);

@immutable
class BackupState {
  const BackupState({this.email, this.remote, this.auto = true, this.busy, this.error, this.checked = false});

  /// The Google account backups go to, once connected.
  final String? email;
  final DriveBackupInfo? remote;
  final bool auto;

  /// "Backing up…" / "Restoring…" while working.
  final String? busy;
  final String? error;

  /// Drive has been asked at least once this session.
  final bool checked;

  BackupState copyWith({String? email, DriveBackupInfo? remote, bool? auto, String? busy, String? error, bool? checked, bool clearBusy = false, bool clearError = false}) =>
      BackupState(
        email: email ?? this.email,
        remote: remote ?? this.remote,
        auto: auto ?? this.auto,
        busy: clearBusy ? null : (busy ?? this.busy),
        error: clearError ? null : (error ?? this.error),
        checked: checked ?? this.checked,
      );
}

/// Backs the whole ledger up to the user's Drive app folder and restores it.
class BackupController extends Notifier<BackupState> {
  static const _autoKey = 'backup_auto';
  static const _lastKey = 'backup_last';

  DriveBackup get _drive => ref.read(driveBackupProvider);

  @override
  BackupState build() {
    Future.microtask(_load);
    return const BackupState();
  }

  Future<void> _load() async {
    final settings = ref.read(settingsRepositoryProvider);
    final auto = (await settings.watchValue(_autoKey).first) != 'false';
    state = state.copyWith(auto: auto);
    // Quietly show what's in Drive if a Google account is already on this app.
    try {
      final account = await _drive.connect(interactive: false);
      if (account == null) return;
      state = state.copyWith(email: account.email);
      final remote = await _drive.latest(account);
      state = state.copyWith(remote: remote, checked: true);
    } catch (_) {
      // Not granted yet, or offline: the screen offers "Back up now".
    }
  }

  Future<void> setAuto(bool on) async {
    state = state.copyWith(auto: on);
    await ref.read(settingsRepositoryProvider).setValue(_autoKey, '$on');
  }

  Future<void> backUpNow() => _run('Backing up…', interactive: true, (account) async {
        final info = await _drive.upload(account, await _snapshot());
        await ref.read(settingsRepositoryProvider).setValue(_lastKey, DateTime.now().toIso8601String());
        state = state.copyWith(remote: info);
      });

  /// Once a day when the app opens, only after the user has backed up once
  /// (so it never triggers a Google prompt by itself).
  Future<void> autoBackUpIfDue() async {
    final settings = ref.read(settingsRepositoryProvider);
    if ((await settings.watchValue(_autoKey).first) == 'false') return;
    final last = DateTime.tryParse(await settings.watchValue(_lastKey).first ?? '');
    if (last == null || DateTime.now().difference(last) < const Duration(hours: 24)) return;
    try {
      final account = await _drive.connect(interactive: false);
      if (account == null) return;
      await _drive.upload(account, await _snapshot());
      await settings.setValue(_lastKey, DateTime.now().toIso8601String());
    } catch (_) {
      // Silent: the next open tries again, and Settings shows the last good backup.
    }
  }

  /// Removes the backup from Drive. The ledger on this phone is untouched.
  Future<void> deleteRemote() => _run('Deleting…', interactive: true, (account) async {
        final remote = await _drive.latest(account);
        if (remote != null) await _drive.delete(account, remote);
        await ref.read(settingsRepositoryProvider).setValue(_lastKey, '');
        state = BackupState(email: state.email, auto: state.auto, busy: state.busy, checked: true);
      });

  /// Replaces everything on this phone with the Drive backup.
  Future<bool> restore() async {
    var ok = false;
    await _run('Restoring…', interactive: true, (account) async {
      final remote = await _drive.latest(account);
      if (remote == null) throw const DriveException('There\'s no Hisplit backup in this Google account yet.');
      final bytes = await _drive.download(account, remote);
      await _replaceDatabase(bytes);
      ok = true;
    });
    return ok;
  }

  Future<void> _run(String label, Future<void> Function(GoogleSignInAccount account) work, {required bool interactive}) async {
    if (state.busy != null) return;
    state = state.copyWith(busy: label, clearError: true);
    try {
      final account = await _drive.connect(interactive: interactive);
      if (account == null) {
        state = state.copyWith(clearBusy: true);
        return;
      }
      state = state.copyWith(email: account.email);
      await work(account);
      state = state.copyWith(clearBusy: true, checked: true);
    } on DriveException catch (e) {
      state = state.copyWith(clearBusy: true, error: e.message);
    } on FormatException catch (e) {
      state = state.copyWith(clearBusy: true, error: e.message);
    } catch (_) {
      state = state.copyWith(clearBusy: true, error: 'Something went wrong. Your data on this phone is unchanged.');
    }
  }

  /// A consistent copy of the live database, safe to take while it's in use.
  Future<Uint8List> _snapshot() async {
    final tmp = File('${(await getTemporaryDirectory()).path}/hisplit-snapshot.sqlite');
    if (tmp.existsSync()) tmp.deleteSync();
    await ref.read(databaseProvider).customStatement('VACUUM INTO ?', [tmp.path]);
    final bytes = await tmp.readAsBytes();
    tmp.deleteSync();
    return bytes;
  }

  Future<void> _replaceDatabase(Uint8List bytes) async {
    final dir = (await getApplicationDocumentsDirectory()).path;
    final candidate = File('$dir/hisplit-restore.sqlite');
    await candidate.writeAsBytes(bytes, flush: true);
    checkBackupFile(candidate.path); // throws FormatException with a readable reason

    // Keep what's on the phone now, just in case.
    final safety = File('$dir/hisplit-before-restore.sqlite');
    if (safety.existsSync()) safety.deleteSync();
    await ref.read(databaseProvider).customStatement('VACUUM INTO ?', [safety.path]);

    await ref.read(databaseProvider).close();
    for (final suffix in ['', '-wal', '-shm', '-journal']) {
      final f = File('$dir/hisplit.sqlite$suffix');
      if (f.existsSync()) f.deleteSync();
    }
    await candidate.rename('$dir/hisplit.sqlite');
    // Every repository and stream rebuilds on the restored file.
    ref.invalidate(databaseProvider);

    // A backup is only as fresh as the day it was taken, so a restore leaves
    // the ledger short of every payment since — while the messages that
    // prove them are still in the phone's inbox. Catch up from there, which
    // is free of duplicates because rows dedupe on smsHash.
    try {
      await ref.read(smsSyncProvider.notifier).reimportInbox();
    } catch (_) {
      // The restore itself succeeded; a failed catch-up must not undo it.
      // The user can re-read the inbox by hand from Settings.
    }
  }
}

/// Throws a [FormatException] unless [path] is a Hisplit database this app can open.
void checkBackupFile(String path) {
  final raf = File(path).openSync();
  final header = raf.readSync(16);
  raf.closeSync();
  if (String.fromCharCodes(header.take(15)) != 'SQLite format 3') {
    throw const FormatException('That file isn\'t a Hisplit backup.');
  }
  final db = sql.sqlite3.open(path, mode: sql.OpenMode.readOnly);
  try {
    final version = db.select('PRAGMA user_version').first.values.first as int;
    final hasLedger = db.select("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'transactions'").isNotEmpty;
    if (!hasLedger) throw const FormatException('That file isn\'t a Hisplit backup.');
    if (version > AppDatabase.currentSchema) {
      throw const FormatException('This backup is from a newer Hisplit. Update the app, then restore.');
    }
  } finally {
    db.dispose();
  }
}
