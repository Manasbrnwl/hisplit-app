import 'package:flutter/foundation.dart';

import 'backup_schedule.dart';
import 'categories.dart';
import 'envelopes.dart';
import 'goals.dart';
import 'money.dart';
import 'plan.dart';

/// How much a warning deserves to interrupt.
///
/// Three levels, not five: the point of a level is that the user learns what
/// each one means, and nobody learns five.
enum WarnLevel {
  /// Money is about to go wrong, or already has.
  urgent,

  /// Worth knowing today.
  notable,

  /// Something is switched off or not working, with no deadline.
  setup,
}

/// Where tapping a warning should go.
enum WarnTarget { plan, bills, goals, ledger, settings, alerts, teach, forecast }

@immutable
class Warning {
  const Warning({
    required this.id,
    required this.level,
    required this.title,
    required this.short,
    required this.body,
    required this.target,
    this.action,
  });

  /// Stable, so a dismissal can be remembered against it.
  final String id;
  final WarnLevel level;

  /// What is wrong, as a statement. Never a question, never an exclamation.
  final String title;

  /// The same thing in a tile's worth of room — about eighteen characters.
  /// Home shows the worst warning beside the bills, at half the width, and
  /// a sentence ellipsised down to "3 categories are o…" tells nobody
  /// anything. Written, not truncated.
  final String short;

  /// Why it matters and what to do, in one or two sentences.
  final String body;
  final WarnTarget target;
  final String? action;
}

/// Everything Hisplit currently has to say, worst first.
///
/// Gathered in one place rather than scattered across the screens that
/// happen to know each fact, so that "is anything wrong?" has a single
/// answer the user can go and read.
abstract final class Warnings {
  /// Below this, a bill is close enough to plan around.
  static const billSoonDays = 5;

  static List<Warning> compose({
    required PlanSummary? summary,
    required EnvelopePlan? envelopes,
    required GoalsSummary? goals,
    required CategorySet categories,
    required BackupSchedule? backup,
    required bool smsGranted,
    required bool popupBlocked,
    required int skippedMessages,
    required Paise billsDueSoon,
    required int billsDueSoonCount,
  }) {
    final out = <Warning>[];

    // --- money, soonest consequence first ---------------------------------

    if (summary != null && summary.shortfall) {
      out.add(Warning(
        id: 'shortfall',
        level: WarnLevel.urgent,
        title: 'You have promised more than you have',
        short: 'Over-promised',
        body: '${formatInr(summary.toTrim)} more is spoken for than is in your account. '
            'Nothing has gone wrong yet — this is a plan, not a debt — but something has to give.',
        target: WarnTarget.plan,
        action: 'See what is promised',
      ));
    }

    if (billsDueSoonCount > 0) {
      out.add(Warning(
        id: 'bills-soon',
        level: WarnLevel.urgent,
        title: billsDueSoonCount == 1
            ? 'A bill is due within $billSoonDays days'
            : '$billsDueSoonCount bills are due within $billSoonDays days',
        short: billsDueSoonCount == 1 ? 'Bill due soon' : '$billsDueSoonCount bills due soon',
        body: '${formatInr(billsDueSoon)} in total. They are already counted as promised, '
            'so your safe-to-spend figure holds — as long as the money stays put.',
        target: WarnTarget.bills,
        action: 'See the bills',
      ));
    }

    if (envelopes != null) {
      final over = envelopes.over;
      if (over.isNotEmpty) {
        final names = [for (final e in over) categories.byId(e.category).name];
        out.add(Warning(
          id: 'over-budget',
          level: WarnLevel.notable,
          title: over.length == 1 ? '${names.first} is over its limit' : '${over.length} categories are over',
          short: over.length == 1 ? '1 over budget' : '${over.length} over budget',
        body: '${names.join(', ')}. Over by ${formatInr(over.fold<Paise>(0, (a, e) => a + (e.spent - e.limit)))} '
              'in total. The limits are yours to move if they were never right.',
          target: WarnTarget.plan,
          action: 'Open the plan',
        ));
      }
    }

    if (goals != null) {
      final slipping = [for (final g in goals.active) if (!g.done && !g.onTrack) g];
      if (slipping.isNotEmpty) {
        out.add(Warning(
          id: 'goals-slipping',
          level: WarnLevel.notable,
          title: slipping.length == 1 ? '${slipping.first.name} is behind' : '${slipping.length} goals are behind',
          short: slipping.length == 1 ? '1 goal behind' : '${slipping.length} goals behind',
        body: 'At this rate they will not be met by their dates. Moving the date is '
              'as valid an answer as putting more aside.',
          target: WarnTarget.goals,
          action: 'Open goals',
        ));
      }
    }

    if (summary != null && summary.monthSurvives == false) {
      out.add(Warning(
        id: 'forecast',
        level: WarnLevel.notable,
        title: 'At your usual rate the month runs out',
        short: 'Month runs short',
        body: 'Based on what you have actually spent per day, not on a guess. '
            'The forecast says where, and what would change it.',
        target: WarnTarget.forecast,
        action: 'See the forecast',
      ));
    }

    // --- things that are switched off ------------------------------------

    if (!smsGranted) {
      out.add(const Warning(
        id: 'sms-off',
        level: WarnLevel.setup,
        title: 'Hisplit cannot read your bank messages',
        short: 'SMS access is off',
        body: 'This is where the whole ledger comes from. Without it nothing fills '
            'itself in and every spend has to be typed.',
        target: WarnTarget.ledger,
        action: 'Turn it on',
      ));
    }

    if (backup?.warning case final w?) {
      out.add(Warning(
        id: 'backup',
        level: WarnLevel.setup,
        title: backup!.neverRun ? 'Your ledger has never been backed up' : 'Backup has stopped running',
        short: backup.neverRun ? 'No backup yet' : 'Backup stalled',
        body: w,
        target: WarnTarget.settings,
        action: 'Open backup',
      ));
    }

    if (popupBlocked) {
      out.add(const Warning(
        id: 'popup-blocked',
        level: WarnLevel.setup,
        title: 'The payment popup is being blocked',
        short: 'Popup blocked',
        body: 'Your phone grants the permission and then refuses to draw the popup. '
            'A notification arrives instead, which does the same job a little later.',
        target: WarnTarget.alerts,
        action: 'See what to change',
      ));
    }

    if (skippedMessages > 0) out.add(skipped(skippedMessages));

    return out;
  }

  /// Messages the rules could not read.
  ///
  /// Public because finding them means scanning the inbox, which is too
  /// expensive to run behind every screen: the screen that can afford it
  /// counts them and adds this itself, rather than every screen paying.
  static Warning skipped(int n) => Warning(
        id: 'skipped',
        level: WarnLevel.setup,
        title: n == 1
            ? 'One message could not be read as a payment'
            : '$n messages could not be read as payments',
        short: n == 1 ? '1 unread message' : '$n unread messages',
        body: 'They may be payments in a format Hisplit has not met, or they may be '
            'nothing at all. Either way they are not in your ledger until you say so.',
        target: WarnTarget.teach,
        action: 'Review them',
      );

  /// The most urgent one, for a single line on Home.
  static Warning? top(List<Warning> all) => all.isEmpty ? null : all.first;

  static int countAt(List<Warning> all, WarnLevel level) => all.where((w) => w.level == level).length;
}

/// A limit of the app, stated plainly.
///
/// People trust a tool that says what it cannot do more than one that is
/// silent about it, and every one of these has been mistaken for a bug at
/// some point.
@immutable
class Limitation {
  const Limitation(this.title, this.body);

  final String title;
  final String body;

  /// Everything Hisplit currently cannot answer, and why.
  static const all = <Limitation>[
    Limitation(
      'Cash you do not tell it about',
      'Nothing sends a message when you pay with notes. Cash spending exists in '
          'Hisplit only where you have added it by hand, so a ledger that looks '
          'too tidy may simply be missing the cash.',
    ),
    Limitation(
      'Your real bank balance',
      'Hisplit never connects to a bank. The balance it shows is whatever figure '
          'the last message happened to mention, so it is as old as that message '
          'and it knows nothing about accounts whose banks do not quote a balance.',
    ),
    Limitation(
      'Payments from banks that do not send alerts',
      'The ledger is built from the alerts your banks already send. An account '
          'with alerts switched off, or a bank that sends them only by email, is '
          'invisible to Hisplit.',
    ),
    Limitation(
      'What a payment was actually for',
      'A bank message gives a payee, not a purpose. Hisplit guesses the category '
          'from the name and from what you have corrected before, and it will be '
          'wrong about shops it has not seen. Correcting one teaches it the rest.',
    ),
    Limitation(
      'Money that has not arrived',
      'Expected income and what friends owe you are shown beside the plan and '
          'never added to what is safe to spend. People treat probable money as '
          'certain, and the cost of being wrong is the missed commitment.',
    ),
    Limitation(
      'Anything on your other devices',
      'There is no Hisplit account and no Hisplit server. This phone is the only '
          'copy, apart from a backup you switch on, in your own Google Drive.',
    ),
    Limitation(
      'Whether a split was ever settled in real life',
      'Hisplit matches a repayment when a credit arrives that fits what someone '
          'owes. Cash handed over in person is invisible until you record it.',
    ),
  ];
}
