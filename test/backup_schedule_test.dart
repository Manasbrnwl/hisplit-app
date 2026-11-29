import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/backup_schedule.dart';

void main() {
  final now = DateTime(2026, 11, 29, 18);
  BackupSchedule at(BackupFrequency f, DateTime? last, {bool connected = true}) =>
      BackupSchedule(frequency: f, lastAt: last, now: now, connected: connected);

  group('reading what is stored', () {
    test('a choice made with the old switch is kept, either way round', () {
      expect(BackupFrequency.read('true'), BackupFrequency.daily);
      expect(BackupFrequency.read('false'), BackupFrequency.off,
          reason: 'turning backup off and finding it on again is the worst of the three');
    });

    test("nothing stored is nobody's choice, so the default applies", () {
      expect(BackupFrequency.read(null), BackupFrequency.weekly);
      expect(BackupFrequency.read(''), BackupFrequency.weekly);
      expect(BackupFrequency.read('nonsense'), BackupFrequency.weekly);
    });

    test('the three values round-trip through their own names', () {
      for (final f in BackupFrequency.values) {
        expect(BackupFrequency.read(f.name), f);
      }
    });
  });

  group('when the next one is due', () {
    test('weekly is due seven days after the last', () {
      expect(at(BackupFrequency.weekly, now.subtract(const Duration(days: 6))).due, isFalse);
      expect(at(BackupFrequency.weekly, now.subtract(const Duration(days: 7))).due, isTrue);
    });

    test('daily is due a day after the last', () {
      expect(at(BackupFrequency.daily, now.subtract(const Duration(hours: 23))).due, isFalse);
      expect(at(BackupFrequency.daily, now.subtract(const Duration(hours: 24))).due, isTrue);
    });

    test('off is never due, however long it has been', () {
      final s = at(BackupFrequency.off, now.subtract(const Duration(days: 400)));
      expect(s.due, isFalse);
      expect(s.nextDue, isNull);
    });

    test('a backup that never ran is not due, so it cannot start a Google prompt by itself', () {
      expect(at(BackupFrequency.weekly, null).due, isFalse,
          reason: 'automatic backup only ever continues what the user started by hand');
    });
  });

  group('overdue', () {
    test('a little late is not a warning', () {
      // Weekly, nine days: late, but people do not open an app every day.
      expect(at(BackupFrequency.weekly, now.subtract(const Duration(days: 9))).overdue, isFalse);
      expect(at(BackupFrequency.weekly, now.subtract(const Duration(days: 9))).warning, isNull);
    });

    test('a whole extra interval missed is', () {
      final s = at(BackupFrequency.weekly, now.subtract(const Duration(days: 14)));
      expect(s.overdue, isTrue);
      expect(s.warning, contains('14 days ago'));
    });

    test('daily warns at two days, not one', () {
      expect(at(BackupFrequency.daily, now.subtract(const Duration(days: 1, hours: 2))).overdue, isFalse);
      expect(at(BackupFrequency.daily, now.subtract(const Duration(days: 2))).overdue, isTrue);
    });

    test('off is never overdue: the user chose this', () {
      expect(at(BackupFrequency.off, now.subtract(const Duration(days: 400))).overdue, isFalse);
    });
  });

  group('what the card says', () {
    test('never backed up, with an account: it can be done right now', () {
      final s = at(BackupFrequency.weekly, null);
      expect(s.summary, 'Not backed up yet.');
      expect(s.warning, contains('Back up now'));
    });

    test('never backed up, no account: say what is missing first', () {
      expect(at(BackupFrequency.weekly, null, connected: false).warning, contains('Connect a Google account'));
    });

    test('off and never backed up names the actual risk', () {
      final s = at(BackupFrequency.off, null);
      expect(s.warning, contains('only on this phone'));
    });

    test('off but backed up once is not a problem, and does not promise a next one', () {
      final s = at(BackupFrequency.off, now.subtract(const Duration(days: 3)));
      expect(s.warning, isNull);
      expect(s.summary, 'Backed up 3 days ago. Automatic backup is off.');
    });

    test('on schedule says when the next one is', () {
      expect(
        at(BackupFrequency.weekly, now.subtract(const Duration(days: 2))).summary,
        'Backed up 2 days · next in 5 days',
      );
    });

    test('due now promises nothing it cannot keep', () {
      // Backup runs on open, so the honest statement is "when you open it".
      expect(
        at(BackupFrequency.weekly, now.subtract(const Duration(days: 8))).summary,
        contains('when you open Hisplit'),
      );
    });

    test('hours and minutes read as themselves', () {
      expect(at(BackupFrequency.weekly, now.subtract(const Duration(minutes: 40))).summary, startsWith('Backed up 40 min'));
      expect(at(BackupFrequency.weekly, now.subtract(const Duration(hours: 5))).summary, startsWith('Backed up 5 h'));
      expect(at(BackupFrequency.weekly, now.subtract(const Duration(seconds: 20))).summary, startsWith('Backed up a moment'));
    });

    test('past a fortnight it counts in weeks', () {
      expect(at(BackupFrequency.off, now.subtract(const Duration(days: 21))).summary, startsWith('Backed up 3 weeks'));
    });
  });
}
