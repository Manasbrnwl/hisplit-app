import 'package:flutter/foundation.dart';

import 'categories.dart';
import 'envelopes.dart';
import 'goals.dart';
import 'money.dart';
import 'month.dart';

/// The month-end wrap.
///
/// People judge a stretch of time by how it ended, so this is the message the
/// next month's habit is built on. It reports what was **kept**, not what was
/// overspent: a month that went badly is stated plainly once and then turned
/// towards what happens next. No score, no streak, no grade.
@immutable
class MonthWrap {
  const MonthWrap({required this.title, required this.body, required this.month});

  final String title;
  final String body;
  final MonthKey month;

  static const _names = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  static MonthWrap compose({
    required MonthKey month,
    required EnvelopePlan envelopes,
    required GoalsSummary goals,
    required Paise spent,
    CategorySet? categories,
  }) {
    final name = _names[month.month - 1];
    final planned = envelopes.totalLimit;
    final kept = planned - spent;

    final title = planned <= 0
        ? '$name, wrapped'
        : kept > 0
            ? 'You kept ${formatInr(kept)} of your plan'
            : kept == 0
                ? 'You spent your plan exactly'
                : 'You went ${formatInr(-kept)} past the plan';

    final parts = <String>[
      if (planned > 0) '${formatInr(spent)} spent against ${formatInr(planned)} planned.' else '${formatInr(spent)} spent in $name.',
    ];

    // The nearest goal, so the message ends on something ahead rather than
    // something finished.
    final next = goals.active.isEmpty ? null : goals.active.first;
    if (next != null) {
      final months = next.monthsLeft;
      parts.add(next.done
          ? '${next.name} is met.'
          : '${next.name} is $months ${months == 1 ? 'month' : 'months'} away.');
    }

    final over = envelopes.over;
    if (over.isNotEmpty && planned > 0) {
      parts.add(over.length == 1
          ? '${(categories ?? CategorySet.builtIn).byId(over.first.category).name} went over.'
          : '${over.length} categories went over.');
    }

    return MonthWrap(title: title, body: parts.join(' '), month: month);
  }
}
