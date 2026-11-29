import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/backup_schedule.dart';
import 'package:hisplit/core/categories.dart';
import 'package:hisplit/core/envelopes.dart';
import 'package:hisplit/core/goals.dart';
import 'package:hisplit/core/money.dart';
import 'package:hisplit/core/month.dart';
import 'package:hisplit/core/plan.dart';
import 'package:hisplit/core/warnings.dart';

final _now = DateTime(2026, 11, 20, 12);
const _month = MonthKey(2026, 11);

PlanSummary _plan({int balance = 50000 * 100, int bills = 0, int goals = 0, int owed = 0}) => PlanSummary(
      month: _month,
      now: _now,
      balance: balance,
      balanceAt: _now,
      balanceAccount: 'HDFC ••4821',
      balanceMessages: 3,
      billsDue: bills,
      billCount: bills > 0 ? 1 : 0,
      goalsOwed: goals,
      goalCount: goals > 0 ? 1 : 0,
      owedToFriends: owed,
      spentThisMonth: rupees(1000),
      expectedIncome: 0,
      couldComeBack: 0,
      averageDailySpend: 0,
      daysOfHistory: 0,
    );

EnvelopePlan _envelopes(List<Envelope> e) => EnvelopePlan(month: _month, envelopes: e, monthsOfHistory: 6);

Envelope _env(String cat, {required int limit, required int spent}) =>
    Envelope(category: cat, limit: rupees(limit), spent: rupees(spent), userSet: true, estimated: false);

GoalProgress _goal(String name, {required int target, required int saved, required DateTime due}) =>
    GoalProgress(id: 1, name: name, target: rupees(target), targetDate: due, saved: rupees(saved), savedThisMonth: 0, now: _now);

List<Warning> _run({
  PlanSummary? summary,
  EnvelopePlan? envelopes,
  GoalsSummary? goals,
  BackupSchedule? backup,
  bool smsGranted = true,
  bool popupBlocked = false,
  int skipped = 0,
  int billsDueSoon = 0,
  int billsDueSoonCount = 0,
}) =>
    Warnings.compose(
      summary: summary,
      envelopes: envelopes,
      goals: goals,
      categories: CategorySet.builtIn,
      backup: backup,
      smsGranted: smsGranted,
      popupBlocked: popupBlocked,
      skippedMessages: skipped,
      billsDueSoon: billsDueSoon,
      billsDueSoonCount: billsDueSoonCount,
    );

void main() {
  test('a healthy month has nothing to say', () {
    final w = _run(
      summary: _plan(),
      envelopes: _envelopes([_env('food', limit: 5000, spent: 1000)]),
      goals: const GoalsSummary(goals: []),
      backup: BackupSchedule(frequency: BackupFrequency.weekly, lastAt: _now, now: _now, connected: true),
    );
    expect(w, isEmpty, reason: 'an app that always has something to warn about is one nobody reads');
  });

  group('money', () {
    test('promising more than you have is the most urgent thing there is', () {
      final w = _run(summary: _plan(balance: rupees(1000), bills: rupees(4000)));
      expect(w.first.id, 'shortfall');
      expect(w.first.level, WarnLevel.urgent);
      expect(w.first.body, contains('₹3,000'));
      expect(w.first.body, contains('not a debt'), reason: 'the point is that nothing has gone wrong yet');
    });

    test('a bill within five days is urgent, and says the figure', () {
      final w = _run(billsDueSoon: rupees(3295), billsDueSoonCount: 1);
      expect(w.single.id, 'bills-soon');
      expect(w.single.title, contains('A bill is due'));
      expect(w.single.body, contains('₹3,295'));
    });

    test('several bills are counted, not listed one by one', () {
      final w = _run(billsDueSoon: rupees(9000), billsDueSoonCount: 3);
      expect(w.single.title, '3 bills are due within 5 days');
    });

    test('over budget names the categories, by the user\'s own names', () {
      final w = _run(envelopes: _envelopes([
        _env('food', limit: 2000, spent: 2500),
        _env('travel', limit: 1000, spent: 1200),
      ]));
      expect(w.single.id, 'over-budget');
      expect(w.single.title, '2 categories are over');
      expect(w.single.body, contains('Food & dining'));
      expect(w.single.body, contains('Travel'));
      expect(w.single.body, contains('₹700'), reason: '500 over plus 200 over');
    });

    test('a category exactly on its limit is not over', () {
      expect(_run(envelopes: _envelopes([_env('food', limit: 2000, spent: 2000)])), isEmpty);
    });

    test('a goal that will not be met in time says so, and offers moving the date', () {
      final w = _run(goals: GoalsSummary(goals: [_goal('Bike', target: 40000, saved: 100, due: DateTime(2026, 12, 31))]));
      expect(w.single.id, 'goals-slipping');
      expect(w.single.body, contains('Moving the date'));
    });

    test('a goal already met is never behind', () {
      final w = _run(goals: GoalsSummary(goals: [_goal('Bike', target: 1000, saved: 1000, due: DateTime(2026, 12, 31))]));
      expect(w, isEmpty);
    });
  });

  group('things that are switched off', () {
    test('no SMS access says what is actually lost', () {
      final w = _run(smsGranted: false);
      expect(w.single.id, 'sms-off');
      expect(w.single.level, WarnLevel.setup);
      expect(w.single.body, contains('typed'));
    });

    test('a backup problem is passed through in the schedule\'s own words', () {
      final b = BackupSchedule(frequency: BackupFrequency.weekly, lastAt: null, now: _now, connected: true);
      final w = _run(backup: b);
      expect(w.single.id, 'backup');
      expect(w.single.title, 'Your ledger has never been backed up');
      expect(w.single.body, b.warning, reason: 'two wordings of one fact is how they drift apart');
    });

    test('a healthy backup says nothing', () {
      final b = BackupSchedule(frequency: BackupFrequency.weekly, lastAt: _now, now: _now, connected: true);
      expect(_run(backup: b), isEmpty);
    });

    test('a blocked popup explains that a notification still arrives', () {
      final w = _run(popupBlocked: true);
      expect(w.single.id, 'popup-blocked');
      expect(w.single.body, contains('notification'));
    });

    test('unread messages are not claimed to be payments', () {
      final w = _run(skipped: 4);
      expect(w.single.title, '4 messages could not be read as payments');
      expect(w.single.body, contains('may be nothing at all'));
    });

    test('one of them reads as one', () {
      expect(_run(skipped: 1).single.title, 'One message could not be read as a payment');
    });
  });

  group('order', () {
    test('money comes before settings, and the worst money first', () {
      final w = _run(
        summary: _plan(balance: rupees(100), bills: rupees(5000)),
        envelopes: _envelopes([_env('food', limit: 2000, spent: 2500)]),
        smsGranted: false,
        billsDueSoon: rupees(5000),
        billsDueSoonCount: 1,
      );
      expect(w.map((x) => x.id), ['shortfall', 'bills-soon', 'over-budget', 'sms-off']);
      expect(Warnings.top(w)?.id, 'shortfall');
    });

    test('the levels can be counted, for a line that says how many', () {
      final w = _run(
        summary: _plan(balance: rupees(100), bills: rupees(5000)),
        envelopes: _envelopes([_env('food', limit: 2000, spent: 2500)]),
        smsGranted: false,
        popupBlocked: true,
      );
      expect(Warnings.countAt(w, WarnLevel.urgent), 1);
      expect(Warnings.countAt(w, WarnLevel.notable), 1);
      expect(Warnings.countAt(w, WarnLevel.setup), 2);
    });

    test('nothing to warn about means no top warning at all', () {
      expect(Warnings.top(const []), isNull);
    });
  });

  group('what the app says it cannot do', () {
    test('every limitation is a real sentence, not a stub', () {
      expect(Limitation.all, isNotEmpty);
      for (final l in Limitation.all) {
        expect(l.title.length, greaterThan(8), reason: l.title);
        expect(l.body.length, greaterThan(60), reason: '${l.title} needs to say why, not just what');
        expect(l.title.endsWith('.'), isFalse, reason: 'a heading is not a sentence: ${l.title}');
      }
    });

    test('the ones people mistake for bugs are all covered', () {
      final text = [for (final l in Limitation.all) '${l.title} ${l.body}'].join(' ').toLowerCase();
      for (final topic in ['cash', 'balance', 'category', 'backup', 'alerts']) {
        expect(text, contains(topic), reason: 'nothing explains $topic');
      }
    });
  });

  group('the short form has to fit a half-width tile', () {
    // Home shows the worst warning beside the bills. There is room for a
    // marker and about eighteen characters; past that it ellipsises, and a
    // warning cut to "3 categories are o…" has stopped being a warning.
    const limit = 20;

    void check(List<Warning> ws) {
      for (final w in ws) {
        expect(w.short.length, lessThanOrEqualTo(limit), reason: '${w.id}: "${w.short}"');
        expect(w.short.trim(), w.short, reason: '${w.id} has loose whitespace');
        expect(w.short.endsWith('.'), isFalse, reason: '${w.id} is a label, not a sentence');
      }
    }

    test('every warning fits, at one and at many', () {
      check(_run(
        summary: _plan(balance: rupees(100), bills: rupees(5000)),
        envelopes: _envelopes([_env('food', limit: 1, spent: 2)]),
        goals: GoalsSummary(goals: [_goal('Bike', target: 40000, saved: 1, due: DateTime(2026, 12, 31))]),
        backup: BackupSchedule(frequency: BackupFrequency.weekly, lastAt: null, now: _now, connected: true),
        smsGranted: false,
        popupBlocked: true,
        billsDueSoon: rupees(9000),
        billsDueSoonCount: 1,
      ));
      check([Warnings.skipped(1), Warnings.skipped(12)]);
    });

    test('plural and two-digit forms still fit', () {
      check(_run(
        envelopes: _envelopes([
          for (var i = 0; i < 12; i++) _env("c$i", limit: 1, spent: 2),
        ]),
        goals: GoalsSummary(goals: [
          for (var i = 0; i < 12; i++) _goal("G$i", target: 40000, saved: 1, due: DateTime(2026, 12, 31)),
        ]),
        billsDueSoon: rupees(9000),
        billsDueSoonCount: 12,
      ));
    });

    test('the short form is never just the title', () {
      final w = _run(summary: _plan(balance: rupees(100), bills: rupees(5000))).single;
      expect(w.short, isNot(w.title));
      expect(w.short.length, lessThan(w.title.length));
    });
  });
}
