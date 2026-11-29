import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/avatar.dart';
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';
import '../split/split_screen.dart';
import 'group_screen.dart';
import 'people_sheets.dart';
import 'person_screen.dart';

class PeopleScreen extends ConsumerWidget {
  const PeopleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final people = ref.watch(peopleProvider).value ?? const <PeopleData>[];
    final groups = ref.watch(groupsProvider).value ?? const [];
    final balances = ref.watch(balancesProvider).value ?? const <int, int>{};
    final owed = balances.values.where((v) => v > 0).fold(0, (a, v) => a + v);
    final owe = balances.values.where((v) => v < 0).fold(0, (a, v) => a - v);
    final owedCount = balances.values.where((v) => v > 0).length;
    // With nothing outstanding there is nothing to be loud about: the card
    // earns the brand colour only when it has a balance to show.
    final quiet = owed == 0 && owe == 0;

    // People who owe the most first, then who the user owes, then settled.
    final sorted = [...people]..sort((a, b) => (balances[b.id] ?? 0).compareTo(balances[a.id] ?? 0));
    final biggest = balances.values.fold<int>(0, (a, v) => v.abs() > a ? v.abs() : a);

    return ListView(
      padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 14, 0, 120),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.screenPad),
          child: Row(children: [
            Expanded(child: Text('People', style: t.headlineMedium)),
            CircleIconButton(icon: Icons.person_add_alt_1_rounded, label: 'Add a person', ink: true, onTap: () => showAddPersonSheet(context)),
          ]),
        ),
        if (people.isEmpty)
          _Empty(onAdd: () => showAddPersonSheet(context))
        else ...[
          Container(
            margin: const EdgeInsets.fromLTRB(Space.cardInset, 18, Space.cardInset, 0),
            padding: const EdgeInsets.all(20),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: quiet ? c.surface : c.brand, borderRadius: BorderRadius.circular(Radii.card)),
            child: Stack(clipBehavior: Clip.none, children: [
              if (!quiet)
                Positioned(
                  right: -100,
                  top: -130,
                  child: Container(
                    width: 260,
                    height: 260,
                    decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0x8C8CA0FF), Color(0x008CA0FF)])),
                  ),
                ),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  quiet ? 'All settled' : 'Coming back to you',
                  style: t.bodySmall?.copyWith(color: quiet ? c.textSecondary : Colors.white.withValues(alpha: .78)),
                ),
                const SizedBox(height: 4),
                if (quiet)
                  Text('Nobody owes anybody', style: t.titleMedium)
                else
                  CountUpMoney(amount: owed, style: t.displaySmall?.copyWith(color: Colors.white)),
                const SizedBox(height: 4),
                Text(
                  quiet
                      ? 'Split a bill and the balances show up here.'
                      : [
                          if (owedCount > 0) 'From $owedCount ${owedCount == 1 ? 'person' : 'people'}' else 'Nobody owes you right now',
                          if (owe > 0) 'you owe ${formatInr(owe)}',
                        ].join(' · '),
                  style: t.bodyMedium?.copyWith(
                    color: quiet ? c.textSecondary : Colors.white.withValues(alpha: .85),
                    fontSize: 14,
                  ),
                ),
                if (!quiet) ...[
                  const SizedBox(height: 16),
                  SpineBar(parts: [
                    SpinePart(value: owed, color: Colors.white, label: 'Coming back ${formatInr(owed)}'),
                    SpinePart(value: owe, color: Colors.white.withValues(alpha: .42), label: 'You owe ${formatInr(owe)}'),
                  ]),
                ],
              ]),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.cardInset, Space.sm, Space.cardInset, 0),
            child: Pressable(
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SplitScreen())),
              child: Container(
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(16)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.call_split_rounded, color: c.onInk, size: 19),
                  const SizedBox(width: 8),
                  Text('Split a bill', style: TextStyle(color: c.onInk, fontWeight: FontWeight.w600, fontSize: 15)),
                ]),
              ),
            ),
          ),
          const _SectionTitle('Balances'),
          for (final (i, p) in sorted.indexed)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.cardInset, 0, Space.cardInset, Space.sm),
              child: RiseIn(
                delay: RiseIn.step(i),
                child: _PersonRow(
                  person: p,
                  balance: balances[p.id] ?? 0,
                  // Every row's bar is drawn against the same largest
                  // balance, so the lengths can be compared down the list.
                  largest: biggest,
                ),
              ),
            ),
          _SectionTitle('Groups', action: 'New group', onAction: () => showAddGroupSheet(context)),
          if (groups.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.screenPad),
              child: Text('Groups like "Goa Trip" or "Flat 3B" make splitting a one-tap pick.', style: t.bodySmall),
            ),
          for (final g in groups)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.cardInset, 0, Space.cardInset, Space.sm),
              // A group was write-only: made once, picked while splitting,
              // never openable. This is the way in to what it has cost and
              // to changing who is in it.
              child: Pressable(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => GroupScreen(groupId: g.group.id)),
                ),
                semanticLabel: '${g.group.name}, ${g.members.length + 1} people',
                child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(20)),
                child: Row(children: [
                  SizedBox(
                    width: 28.0 + 20 * (g.members.length.clamp(1, 4) - 1),
                    height: 32,
                    child: Stack(children: [
                      for (var i = 0; i < g.members.length && i < 4; i++)
                        Positioned(
                          left: i * 20.0,
                          child: Container(
                            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c.surface, width: 2)),
                            child: PersonAvatar(name: g.members[i].name, seed: g.members[i].id, size: 28),
                          ),
                        ),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(g.group.name, style: t.bodyLarge)),
                  Text('${g.members.length + 1} people', style: t.bodySmall),
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right_rounded, size: 20, color: c.textTertiary),
                ]),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.screenPad, 22, Space.screenPad, 8),
      child: Row(children: [
        Expanded(child: Text(title, style: t.titleMedium)),
        if (action != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(foregroundColor: context.colors.brand, minimumSize: const Size(48, 44)),
            child: Text(action!, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
      ]),
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.person, required this.balance, required this.largest});
  final PeopleData person;
  final Paise balance;
  final Paise largest;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final (label, color) = balance > 0
        ? ('owes you', c.good)
        : balance < 0
            ? ('you owe', c.bad)
            : ('settled up', c.textSecondary);
    return Pressable(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PersonScreen(personId: person.id))),
      semanticLabel: '${person.name}, ${balance == 0 ? 'settled up' : '$label ${formatInr(balance.abs())}'}',
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            PersonAvatar(name: person.name, seed: person.id),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(person.name, style: t.bodyLarge),
                if (person.upiId != null) Text(person.upiId!, style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              if (balance != 0)
                Text(
                  formatInr(balance.abs()),
                  style: t.titleMedium?.copyWith(color: color, fontSize: 19, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              Text(label, style: t.bodySmall),
            ]),
          ]),
          if (balance != 0 && largest > 0) ...[
            const SizedBox(height: 12),
            AnimatedBar(value: balance.abs() / largest, color: color, height: 6),
          ],
        ]),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(Space.cardInset, 18, Space.cardInset, 0),
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.card)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Add the people you share bills with', style: t.titleMedium),
        const SizedBox(height: 6),
        Text('Flatmates, trip friends, colleagues. They don\'t need Hisplit: you keep the ledger, they get reminders.', style: t.bodySmall),
        const SizedBox(height: 18),
        SheetButton(label: 'Add your first person', onTap: onAdd),
      ]),
    );
  }
}
