import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/money.dart';
import '../../data/providers.dart';
import '../../data/splits_repository.dart';
import '../../theme/tokens.dart';
import '../../widgets/avatar.dart';
import '../../widgets/pressable.dart';
import '../reminders/reminder_screen.dart';
import '../split/split_screen.dart';
import 'people_sheets.dart';

/// One friend's ledger: what they owe, how it got there, settle up.
class PersonScreen extends ConsumerWidget {
  const PersonScreen({super.key, required this.personId});
  final int personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final person = ref.watch(peopleProvider).value?.where((p) => p.id == personId).firstOrNull;
    final balance = ref.watch(balancesProvider).value?[personId] ?? 0;
    final history = ref.watch(personHistoryProvider(personId)).value ?? const <HistoryEntry>[];
    final lastReminded = ref.watch(lastRemindedProvider).value?[personId];
    if (person == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final first = person.name.split(' ').first;

    final (label, color) = balance > 0
        ? ('$first owes you', c.good)
        : balance < 0
            ? ('You owe $first', c.bad)
            : ('All settled up', c.textSecondary);

    return Scaffold(
      body: ListView(
        padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 14, 0, 40),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.screenPad - 4),
            child: Row(children: [
              CircleIconButton(icon: Icons.chevron_left_rounded, label: 'Back', onTap: () => Navigator.of(context).pop()),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.screenPad, 14, Space.screenPad, 0),
            child: Row(children: [
              PersonAvatar(name: person.name, seed: person.id, size: 56),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(person.name, style: t.titleMedium?.copyWith(fontSize: 20)),
                  Text([person.upiId, person.email].whereType<String>().join(' · ').ifEmpty('No UPI ID or email yet'), style: t.bodySmall),
                ]),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.screenPad, 20, Space.screenPad, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: t.bodySmall),
              Text(formatInr(balance.abs()), style: t.displaySmall?.copyWith(color: balance == 0 ? c.text : color)),
            ]),
          ),
          if (balance > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.cardInset, 16, Space.cardInset, 0),
              child: _RemindCard(
                first: first,
                lastReminded: lastReminded,
                onTap: () async {
                  final sent = await Navigator.of(context).push(MaterialPageRoute<ReminderSent>(builder: (_) => ReminderScreen(person: person)));
                  if (sent == null || !context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(sent == ReminderSent.gmail ? 'Reminder sent to $first from your Gmail.' : 'Reminder shared with $first.'),
                  ));
                },
              ),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(Space.cardInset, balance > 0 ? Space.sm : 16, Space.cardInset, 0),
            child: Row(children: [
              Expanded(
                child: _Action(
                  label: 'Settle up',
                  icon: Icons.swap_horiz_rounded,
                  ink: balance <= 0,
                  onTap: () => showSettleUpSheet(context, person, balance),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: _Action(
                  label: 'Split a bill',
                  icon: Icons.call_split_rounded,
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SplitScreen(withPersonId: person.id))),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.screenPad, 24, Space.screenPad, 10),
            child: Text('History', style: t.titleMedium),
          ),
          if (history.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.screenPad),
              child: Text('Nothing yet. Split a bill with $first and it shows up here.', style: t.bodySmall),
            ),
          for (final h in history)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.cardInset, 0, Space.cardInset, Space.sm),
              child: _HistoryRow(entry: h),
            ),
        ],
      ),
    );
  }
}

/// "Send Aarav a reminder", with when they were last nudged so the user
/// doesn't nag by accident.
class _RemindCard extends StatelessWidget {
  const _RemindCard({required this.first, required this.lastReminded, required this.onTap});
  final String first;
  final DateTime? lastReminded;
  final VoidCallback onTap;

  static String ago(DateTime at, DateTime now) {
    final d = now.difference(at);
    if (d.inMinutes < 1) return 'just now';
    if (d.inHours < 1) return '${d.inMinutes} min ago';
    if (d.inDays < 1) return '${d.inHours} h ago';
    if (d.inDays == 1) return 'yesterday';
    return '${d.inDays} days ago';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final sub = lastReminded == null ? 'From your Gmail, with a UPI pay button' : 'Last reminded ${ago(lastReminded!, DateTime.now())}';
    return Pressable(
      onTap: onTap,
      semanticLabel: 'Send $first a reminder. $sub',
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(Radii.row)),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: c.onInk.withValues(alpha: .12), shape: BoxShape.circle),
            child: Icon(Icons.mail_outline_rounded, size: 19, color: c.onInk),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Send $first a reminder', style: t.bodyLarge?.copyWith(color: c.onInk, fontWeight: FontWeight.w600)),
              Text(sub, style: t.bodySmall?.copyWith(color: c.onInk.withValues(alpha: .72)), maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: c.onInk.withValues(alpha: .72)),
        ]),
      ),
    );
  }
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}

class _Action extends StatelessWidget {
  const _Action({required this.label, required this.icon, required this.onTap, this.ink = false});
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool ink;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      child: Container(
        height: 52,
        decoration: BoxDecoration(color: ink ? c.ink : c.surface, borderRadius: BorderRadius.circular(16)),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 18, color: ink ? c.onInk : c.text),
          const SizedBox(width: 8),
          Text(label, style: TextStyle(color: ink ? c.onInk : c.text, fontWeight: FontWeight.w600, fontSize: 15)),
        ]),
      ),
    );
  }
}

class _HistoryRow extends ConsumerWidget {
  const _HistoryRow({required this.entry});
  final HistoryEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final h = entry;
    final isRepayment = h.settlementId != null;
    final color = h.isReminder ? c.textSecondary : (isRepayment ? c.good : (h.delta > 0 ? c.text : c.bad));

    return Pressable(
      onTap: isRepayment
          ? () async {
              final undo = await showDialog<bool>(
                context: context,
                builder: (d) => AlertDialog(
                  title: const Text('Undo this repayment?'),
                  content: Text(h.autoMatched
                      ? 'It was matched from a UPI SMS. Undoing puts ${formatInr(h.delta.abs())} back on their balance and the payment back in your ledger as money in.'
                      : 'This puts ${formatInr(h.delta.abs())} back on their balance.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Keep')),
                    TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Undo')),
                  ],
                ),
              );
              if (undo == true) await ref.read(splitsRepositoryProvider).deleteSettlement(h.settlementId!);
            }
          : null,
      semanticLabel: '${h.title}, ${formatInr(h.delta.abs())}, ${h.subtitle}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.row)),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: isRepayment ? c.goodSoft : c.surfaceMuted, shape: BoxShape.circle),
            child: Icon(
              h.isReminder ? Icons.mail_outline_rounded : (isRepayment ? Icons.check_rounded : Icons.call_split_rounded),
              size: 19,
              color: isRepayment ? c.good : c.textSecondary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(h.title, style: t.bodyLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text('${DateFormat('d MMM').format(h.at)} · ${h.subtitle}', style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          Text(formatInr(h.delta.abs()), style: t.bodyLarge?.copyWith(color: color, fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
      ),
    );
  }
}
