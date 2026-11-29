// Flutter ships a `Split` animation curve; this screen means the row.
import 'package:flutter/material.dart' hide Split;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/group_spend.dart';
import '../../core/money.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../data/splits_repository.dart';
import '../../theme/tokens.dart';
import '../../widgets/avatar.dart';
import '../../widgets/glass.dart';
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';
import 'people_sheets.dart';

/// One group: who is in it, what it has spent, and the bills behind that.
///
/// A group used to be write-only — you could make one and pick it while
/// splitting, and never see it again. The question it exists to answer is
/// "what has this trip cost", so that is the headline, and the stretch of
/// time it covers is the one control on the screen.
class GroupScreen extends ConsumerStatefulWidget {
  const GroupScreen({super.key, required this.groupId});

  final int groupId;

  @override
  ConsumerState<GroupScreen> createState() => _GroupScreenState();
}

class _GroupScreenState extends ConsumerState<GroupScreen> {
  GroupPeriod _period = GroupPeriod.week;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final groups = ref.watch(groupsProvider).value ?? const <GroupWithMembers>[];
    final group = groups.where((g) => g.group.id == widget.groupId).firstOrNull;

    // Removed from under us, by this screen's own delete or another device's.
    if (group == null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(Space.screenPad),
            child: Text('This group is gone.', style: t.bodyLarge),
          ),
        ),
      );
    }

    final data = ref.watch(splitsAndSharesProvider).value;
    final now = DateTime.now();
    final spend = data == null
        ? null
        : GroupSpend.compute(
            splits: data.$1,
            shares: data.$2,
            groupId: widget.groupId,
            now: now,
            period: _period,
          );
    final people = {for (final p in ref.watch(peopleProvider).value ?? const <PeopleData>[]) p.id: p};
    final from = _period.startOn(now);
    final splits = data == null
        ? const <Split>[]
        : ([
            for (final s in data.$1)
              if (s.groupId == widget.groupId && (from == null || !s.createdAt.isBefore(from))) s,
          ]..sort((a, b) => b.createdAt.compareTo(a.createdAt)));

    final firstNames = group.members.map((m) => m.name.split(' ').first).join(', ');

    return Scaffold(
      body: ListView(
        padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 14, 0, 44),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.screenPad - 4),
            child: Row(children: [
              CircleIconButton(icon: Icons.chevron_left_rounded, label: 'Back', onTap: () => Navigator.of(context).pop()),
              const Spacer(),
              Pressable(
                onTap: () => showEditGroupSheet(context, group),
                semanticLabel: 'Edit this group',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                  child: Text('Edit', style: t.bodyMedium?.copyWith(color: c.brand, fontWeight: FontWeight.w600)),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.screenPad, 12, Space.screenPad, 4),
            child: Text(group.group.name, style: t.headlineMedium),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.screenPad, 0, Space.screenPad, 14),
            child: Text(
              group.members.isEmpty ? 'Just you' : 'You and $firstNames',
              style: t.bodySmall?.copyWith(color: c.textSecondary),
            ),
          ),
          SizedBox(
            height: 54,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(Space.screenPad, 0, Space.screenPad, 10),
              children: [
                for (final p in GroupPeriod.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(p.label),
                      selected: _period == p,
                      showCheckmark: false,
                      labelStyle: TextStyle(color: _period == p ? c.onInk : c.text, fontWeight: FontWeight.w600),
                      selectedColor: c.ink,
                      backgroundColor: c.surfaceMuted,
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      onSelected: (_) => setState(() => _period = p),
                    ),
                  ),
              ],
            ),
          ),
          if (spend == null)
            const Padding(padding: EdgeInsets.symmetric(vertical: 60), child: Center(child: CircularProgressIndicator()))
          else ...[
            RiseIn(child: _Totals(spend: spend, period: _period)),
            if (!spend.isEmpty) ...[
              RiseIn(delay: RiseIn.step(1), child: _Shares(spend: spend, people: people)),
              RiseIn(delay: RiseIn.step(2), child: _Bills(splits: splits, people: people)),
            ],
          ],
        ],
      ),
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals({required this.spend, required this.period});

  final GroupSpend spend;
  final GroupPeriod period;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final bills = spend.count == 1 ? 'bill' : 'bills';
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.cardInset, 0, Space.cardInset, Space.sm),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.card)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('The group spent', style: t.bodySmall?.copyWith(color: c.textSecondary)),
          const SizedBox(height: 2),
          CountUpMoney(amount: spend.total, style: t.displaySmall),
          const SizedBox(height: 8),
          // Both figures, because they answer different questions: what the
          // trip cost, and what it cost you. One alone gets mistaken for
          // the other.
          Text(
            spend.isEmpty
                ? 'Nothing split in this group over this stretch.'
                : '${formatInr(spend.mine)} of it was your share · ${spend.count} $bills',
            style: t.bodyMedium?.copyWith(color: c.textSecondary),
          ),
        ]),
      ),
    );
  }
}

class _Shares extends StatelessWidget {
  const _Shares({required this.spend, required this.people});

  final GroupSpend spend;
  final Map<int, PeopleData> people;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final biggest = spend.byMember.isEmpty ? 0 : spend.byMember.first.amount;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.screenPad, 16, Space.screenPad, 10),
        child: Text('Whose share', style: t.titleMedium),
      ),
      for (final m in spend.byMember)
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.cardInset, 0, Space.cardInset, Space.sm),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.row)),
            child: Column(children: [
              Row(children: [
                if (m.personId case final id?)
                  PersonAvatar(name: people[id]?.name ?? 'Someone', seed: id, size: 32)
                else
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: c.surfaceMuted, shape: BoxShape.circle),
                    child: Text('You', style: t.bodySmall?.copyWith(fontSize: 10, fontWeight: FontWeight.w700)),
                  ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    // Someone taken out of the group still has shares in
                    // the bills they were part of, so their row has to draw.
                    m.personId == null ? 'You' : (people[m.personId]?.name ?? 'Someone who left'),
                    style: t.bodyLarge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(formatInr(m.amount), style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
              ]),
              const SizedBox(height: 10),
              AnimatedBar(
                value: biggest <= 0 ? 0 : m.amount / biggest,
                color: m.personId == null ? c.brand : c.neutralFill,
                height: 6,
              ),
            ]),
          ),
        ),
    ]);
  }
}

class _Bills extends StatelessWidget {
  const _Bills({required this.splits, required this.people});

  final List<Split> splits;
  final Map<int, PeopleData> people;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    if (splits.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.screenPad, 16, Space.screenPad, 10),
        child: Text('The bills', style: t.titleMedium),
      ),
      for (final s in splits)
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.cardInset, 0, Space.cardInset, Space.sm),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.row)),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    s.title.trim().isEmpty ? 'Split bill' : s.title,
                    style: t.bodyLarge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 1),
                  Text(
                    _detail(s),
                    style: t.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ]),
              ),
              const SizedBox(width: Space.sm),
              Text(formatInr(s.totalPaise), style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
    ]);
  }

  String _detail(Split s) {
    final when = DateFormat('d MMM').format(s.createdAt);
    final payer = s.payerPersonId == null
        ? 'you paid'
        : '${people[s.payerPersonId]?.name.split(' ').first ?? 'someone'} paid';
    return '$when · $payer · your share ${formatInr(s.mySharePaise)}';
  }
}

/// Rename a group, change who is in it, or remove it.
Future<void> showEditGroupSheet(BuildContext context, GroupWithMembers group) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
      builder: (sheet) => GlassSheet(
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
          child: _EditGroup(group: group),
        ),
      ),
    );

class _EditGroup extends ConsumerStatefulWidget {
  const _EditGroup({required this.group});

  final GroupWithMembers group;

  @override
  ConsumerState<_EditGroup> createState() => _EditGroupState();
}

class _EditGroupState extends ConsumerState<_EditGroup> {
  late final _name = TextEditingController(text: widget.group.group.name);
  late final Set<int> _picked = {for (final m in widget.group.members) m.id};
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    final repo = ref.read(splitsRepositoryProvider);
    await repo.renameGroup(widget.group.group.id, _name.text);
    await repo.setGroupMembers(widget.group.group.id, _picked.toList());
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Remove ${widget.group.group.name}?'),
        content: const Text(
          'The bills already split in this group stay exactly as they are, '
          'and so does every balance. Only the group goes.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Keep it')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Remove')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    await ref.read(splitsRepositoryProvider).deleteGroup(widget.group.group.id);
    if (!mounted) return;
    Navigator.of(context).pop(); // the sheet
    Navigator.of(context).pop(); // the group screen behind it
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final people = ref.watch(peopleProvider).value ?? const <PeopleData>[];
    final named = _name.text.trim().isNotEmpty;
    final label = _busy
        ? 'Saving…'
        : !named
            ? 'Name the group'
            : _picked.isEmpty
                ? 'Pick at least one person'
                : 'Save changes';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.screenPad, 10, Space.screenPad, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Center(
          child: Container(width: 36, height: 4, decoration: BoxDecoration(color: c.borderSubtle, borderRadius: BorderRadius.circular(4))),
        ),
        const SizedBox(height: 18),
        Text('Edit group', style: t.headlineSmall),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'Group name',
            filled: true,
            fillColor: c.surfaceMuted,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.button), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 18),
        Text('Who is in it', style: t.bodyLarge),
        const SizedBox(height: 4),
        Text(
          'Taking someone out leaves the bills they were already part of '
          'alone. They still owe what they owed.',
          style: t.bodySmall?.copyWith(color: c.textSecondary),
        ),
        const SizedBox(height: 10),
        PeoplePicker(
          people: people,
          selected: _picked,
          onToggle: (id) => setState(() => _picked.contains(id) ? _picked.remove(id) : _picked.add(id)),
          onAdded: (id) => setState(() => _picked.add(id)),
        ),
        const SizedBox(height: 20),
        SheetButton(label: label, onTap: _busy || !named || _picked.isEmpty ? null : _save),
        const SizedBox(height: 6),
        Pressable(
          onTap: _busy ? null : _delete,
          semanticLabel: 'Remove this group',
          child: SizedBox(
            height: 48,
            child: Center(
              child: Text('Remove this group', style: t.bodyMedium?.copyWith(color: c.bad, fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      ]),
    );
  }
}
