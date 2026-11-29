import 'package:flutter/foundation.dart';

/// How often the ledger copies itself to the user's Drive.
///
/// Automatic backup only ever runs when the app is opened — Hisplit has no
/// server and schedules nothing in the background — so these are intervals
/// after which the next open will back up, not promises about clock times.
enum BackupFrequency {
  off('Off', 'Only when you tap Back up now.'),
  daily('Daily', 'When you open Hisplit, at most once a day.'),
  weekly('Weekly', 'When you open Hisplit, at most once a week.');

  const BackupFrequency(this.label, this.detail);

  final String label;
  final String detail;

  Duration? get every => switch (this) {
        BackupFrequency.off => null,
        BackupFrequency.daily => const Duration(days: 1),
        BackupFrequency.weekly => const Duration(days: 7),
      };

  /// Reads what is stored, including the boolean this setting used to be.
  ///
  /// Someone who turned the old switch off has `false` saved and stays off,
  /// and someone who turned it back on has `true` and keeps daily: a setting
  /// that changes itself during an upgrade is one the user no longer
  /// controls. Nothing stored means the switch was never touched, so there
  /// is no choice to preserve and [fallback] applies.
  static BackupFrequency read(String? stored) => switch (stored) {
        'off' || 'false' => BackupFrequency.off,
        'daily' || 'true' => BackupFrequency.daily,
        'weekly' => BackupFrequency.weekly,
        _ => fallback,
      };

  /// What a fresh install gets. Weekly: often enough that losing the phone
  /// costs days rather than months, rare enough not to be noticed.
  static const fallback = BackupFrequency.weekly;
}

/// Where the backup stands: when it last ran, when it is next due, and
/// whether that is now a problem worth saying out loud.
@immutable
class BackupSchedule {
  const BackupSchedule({
    required this.frequency,
    required this.lastAt,
    required this.now,
    this.connected = false,
  });

  final BackupFrequency frequency;

  /// When a backup last completed, or null if none ever has.
  final DateTime? lastAt;
  final DateTime now;

  /// A Google account is already on the app, so a backup could run without
  /// putting a sign-in prompt in front of the user.
  final bool connected;

  bool get neverRun => lastAt == null;

  DateTime? get nextDue {
    final every = frequency.every;
    final last = lastAt;
    return every == null || last == null ? null : last.add(every);
  }

  /// Should the next open back up?
  bool get due {
    final next = nextDue;
    return next != null && !now.isBefore(next);
  }

  /// A whole extra interval has gone by without a backup.
  ///
  /// Being a little late is normal: the backup runs on open, and people do
  /// not open an app every day. Twice the interval is not lateness, it is a
  /// backup that is not happening — which is the only thing worth a warning,
  /// because a warning that fires on the ordinary case gets ignored.
  bool get overdue {
    final every = frequency.every;
    final last = lastAt;
    if (every == null || last == null) return false;
    return now.difference(last) >= every * 2;
  }

  /// Said on the backup card. Never a number the app cannot stand behind:
  /// with nothing scheduled it reports the past and promises nothing.
  String get summary {
    final last = lastAt;
    if (last == null) return 'Not backed up yet.';
    final ago = _ago(now.difference(last));
    if (frequency == BackupFrequency.off) return 'Backed up $ago ago. Automatic backup is off.';
    if (due) return 'Backed up $ago ago. The next one runs when you open Hisplit.';
    return 'Backed up $ago · next in ${_ago(nextDue!.difference(now))}';
  }

  /// What is wrong, in the user's terms, or null when nothing is.
  String? get warning {
    if (frequency == BackupFrequency.off) {
      return neverRun ? 'Your ledger exists only on this phone. Lose it and it is gone.' : null;
    }
    if (neverRun) {
      return connected
          ? 'No backup has run yet. Tap Back up now to make the first one.'
          : 'No backup has run yet. Connect a Google account to make the first one.';
    }
    if (!overdue) return null;
    final days = now.difference(lastAt!).inDays;
    return 'The last backup was $days days ago, so automatic backup is not '
        'running. Tap Back up now, and check Hisplit can reach the internet.';
  }

  /// "2 h", "5 days" — rounded down, in the largest unit that still says
  /// something true.
  static String _ago(Duration d) {
    if (d.inMinutes < 1) return 'a moment';
    if (d.inMinutes < 60) return '${d.inMinutes} min';
    if (d.inHours < 24) return '${d.inHours} h';
    if (d.inDays < 14) return '${d.inDays} ${d.inDays == 1 ? 'day' : 'days'}';
    final weeks = d.inDays ~/ 7;
    return '$weeks ${weeks == 1 ? 'week' : 'weeks'}';
  }
}
