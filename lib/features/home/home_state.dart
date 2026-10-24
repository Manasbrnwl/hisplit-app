import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';

/// One row in Today's activity.
@immutable
class ActivityItem {
  const ActivityItem({
    required this.mark,
    required this.name,
    required this.subtitle,
    required this.amount,
    required this.tone,
  });

  final String mark; // two-letter logo mark until real merchant logos exist
  final String name;
  final String subtitle;
  final Paise amount; // negative = money out
  final ActivityTone tone;
}

enum ActivityTone { neutral, owedBack, unsplit, merchantWarm, merchantCool }

@immutable
class PendingSplit {
  const PendingSplit({required this.payee, required this.amount, required this.minutesAgo, required this.groupSize});
  final String payee;
  final Paise amount;
  final int minutesAgo;
  final int groupSize; // people in the likely group, including the user
}

@immutable
class HomeState {
  const HomeState({
    required this.userName,
    required this.dailyBudget,
    required this.otherSpendToday,
    required this.pending,
    required this.splitShare,
    required this.owedToYou,
    required this.youOwe,
    required this.otherActivity,
  });

  final String userName;
  final Paise dailyBudget;
  final Paise otherSpendToday; // everything except the bill that needs splitting
  final PendingSplit pending;
  final Paise? splitShare; // null until the pending bill is split
  final Paise owedToYou;
  final Paise youOwe;
  final List<ActivityItem> otherActivity;

  bool get isSplit => splitShare != null;
  Paise get spentToday => otherSpendToday + (splitShare ?? pending.amount);
  Paise get leftToday => dailyBudget - spentToday;
  bool get overBudget => leftToday < 0;
  double get budgetUsed => (spentToday / dailyBudget).clamp(0.0, 1.0);

  List<ActivityItem> get activity => [
        ActivityItem(
          mark: 'RD',
          name: pending.payee,
          subtitle: isSplit ? 'Split ${pending.groupSize} ways · your share' : 'UPI · 9:12 pm · not split yet',
          amount: -(splitShare ?? pending.amount),
          tone: isSplit ? ActivityTone.merchantWarm : ActivityTone.unsplit,
        ),
        ...otherActivity,
      ];

  HomeState copyWith({Paise? splitShare, Paise? owedToYou}) => HomeState(
        userName: userName,
        dailyBudget: dailyBudget,
        otherSpendToday: otherSpendToday,
        pending: pending,
        splitShare: splitShare ?? this.splitShare,
        owedToYou: owedToYou ?? this.owedToYou,
        youOwe: youOwe,
        otherActivity: otherActivity,
      );
}

/// Demo data matching the approved prototype. Swapped for Drift-backed
/// queries once SMS capture (M1) lands.
class HomeController extends Notifier<HomeState> {
  @override
  HomeState build() => HomeState(
        userName: 'Riya',
        dailyBudget: rupees(1200),
        otherSpendToday: rupees(398),
        pending: PendingSplit(payee: 'Rose Dining', amount: rupees(2400), minutesAgo: 12, groupSize: 4),
        splitShare: null,
        owedToYou: rupees(320),
        youOwe: rupees(450),
        otherActivity: [
          ActivityItem(mark: 'NK', name: 'Nisha paid you back', subtitle: 'Matched from UPI SMS', amount: rupees(450), tone: ActivityTone.owedBack),
          ActivityItem(mark: 'SW', name: 'Swiggy', subtitle: 'Card ••4821 · Food', amount: -rupees(318), tone: ActivityTone.merchantWarm),
          ActivityItem(mark: 'CP', name: 'Chai Point', subtitle: 'UPI · Food', amount: -rupees(40), tone: ActivityTone.merchantWarm),
          ActivityItem(mark: 'MT', name: 'Delhi Metro', subtitle: 'UPI · Travel', amount: -rupees(40), tone: ActivityTone.merchantCool),
        ],
      );

  /// Equal split of the pending bill across its likely group.
  void splitPendingEqually() {
    if (state.isSplit) return;
    final share = (state.pending.amount / state.pending.groupSize).round();
    final others = share * (state.pending.groupSize - 1);
    state = state.copyWith(splitShare: share, owedToYou: state.owedToYou + others);
  }
}

final homeProvider = NotifierProvider<HomeController, HomeState>(HomeController.new);
