import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/glass.dart';
import '../../widgets/avatar.dart';
import '../../widgets/pressable.dart';

Future<T?> _sheet<T>(BuildContext context, Widget child) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
      // The sheet's own context: the caller's doesn't see the keyboard.
      builder: (sheet) => GlassSheet(child: Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom), child: child)),
    );

InputDecoration _field(BuildContext context, String label, {String? hint, String? helper}) {
  final c = context.colors;
  return InputDecoration(
    labelText: label,
    hintText: hint,
    helperText: helper,
    helperMaxLines: 2,
    filled: true,
    fillColor: c.surfaceMuted,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
  );
}

class _Handle extends StatelessWidget {
  const _Handle();
  @override
  Widget build(BuildContext context) => Center(
        child: Container(width: 36, height: 4, decoration: BoxDecoration(color: context.colors.borderSubtle, borderRadius: BorderRadius.circular(4))),
      );
}

class SheetButton extends StatelessWidget {
  const SheetButton({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final enabled = onTap != null;
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: enabled ? c.ink : c.borderSubtle, borderRadius: BorderRadius.circular(18)),
        child: Text(label, style: TextStyle(color: enabled ? c.onInk : c.textSecondary, fontWeight: FontWeight.w600, fontSize: 16)),
      ),
    );
  }
}

/// Add a friend. Returns the new person's id.
Future<int?> showAddPersonSheet(BuildContext context) => _sheet<int>(context, const _AddPerson());

class _AddPerson extends ConsumerStatefulWidget {
  const _AddPerson();
  @override
  ConsumerState<_AddPerson> createState() => _AddPersonState();
}

class _AddPersonState extends ConsumerState<_AddPerson> {
  final _name = TextEditingController();
  final _upi = TextEditingController();
  final _email = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _upi.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final ok = _name.text.trim().isNotEmpty;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.screenPad, 10, Space.screenPad, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        const _Handle(),
        const SizedBox(height: 18),
        Text('Add a person', style: t.titleMedium?.copyWith(fontSize: 20)),
        const SizedBox(height: 4),
        Text('Only you see this. They don\'t need the app.', style: t.bodySmall),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: _field(context, 'Name', hint: 'e.g. Nisha Kapoor'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _upi,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          decoration: _field(context, 'UPI ID (optional)', hint: 'nisha@okaxis', helper: 'Lets Hisplit spot their repayments in your bank SMS.'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          decoration: _field(context, 'Email (optional)', helper: 'For payment reminders from your Gmail.'),
        ),
        const SizedBox(height: 20),
        SheetButton(
          label: ok ? 'Add ${_name.text.trim().split(' ').first}' : 'Enter a name',
          onTap: ok
              ? () async {
                  final id = await ref.read(splitsRepositoryProvider).addPerson(name: _name.text, upiId: _upi.text, email: _email.text);
                  if (context.mounted) Navigator.of(context).pop(id);
                }
              : null,
        ),
      ]),
    );
  }
}

/// Create a group from existing people.
Future<void> showAddGroupSheet(BuildContext context) => _sheet<void>(context, const _AddGroup());

class _AddGroup extends ConsumerStatefulWidget {
  const _AddGroup();
  @override
  ConsumerState<_AddGroup> createState() => _AddGroupState();
}

class _AddGroupState extends ConsumerState<_AddGroup> {
  final _name = TextEditingController();
  final _picked = <int>{};

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final people = ref.watch(peopleProvider).value ?? const <PeopleData>[];
    final ok = _name.text.trim().isNotEmpty && _picked.isNotEmpty;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.screenPad, 10, Space.screenPad, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        const _Handle(),
        const SizedBox(height: 18),
        Text('New group', style: t.titleMedium?.copyWith(fontSize: 20)),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: _field(context, 'Group name', hint: 'e.g. Goa Trip, Flat 3B'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        Text('Who\'s in it', style: t.bodyLarge),
        const SizedBox(height: 10),
        PeoplePicker(
          people: people,
          selected: _picked,
          onToggle: (id) => setState(() => _picked.contains(id) ? _picked.remove(id) : _picked.add(id)),
          onAdded: (id) => setState(() => _picked.add(id)),
        ),
        const SizedBox(height: 20),
        SheetButton(
          label: ok ? 'Create ${_name.text.trim()}' : (_name.text.trim().isEmpty ? 'Name the group' : 'Pick at least one person'),
          onTap: ok
              ? () async {
                  await ref.read(splitsRepositoryProvider).addGroup(_name.text, _picked.toList());
                  if (context.mounted) Navigator.of(context).pop();
                }
              : null,
        ),
      ]),
    );
  }
}

/// Chips for choosing people, with an "Add person" chip at the end.
class PeoplePicker extends StatelessWidget {
  const PeoplePicker({super.key, required this.people, required this.selected, required this.onToggle, required this.onAdded});
  final List<PeopleData> people;
  final Set<int> selected;
  final ValueChanged<int> onToggle;
  final ValueChanged<int> onAdded;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final p in people)
        Semantics(
          selected: selected.contains(p.id),
          child: Pressable(
            onTap: () => onToggle(p.id),
            semanticLabel: p.name,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 44,
              padding: const EdgeInsets.fromLTRB(6, 0, 14, 0),
              decoration: BoxDecoration(
                color: selected.contains(p.id) ? c.ink : c.surface,
                border: Border.all(color: selected.contains(p.id) ? c.ink : c.borderSubtle),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Opacity(opacity: selected.contains(p.id) ? 1 : .5, child: PersonAvatar(name: p.name, seed: p.id, size: 32)),
                const SizedBox(width: 8),
                Text(p.name.split(' ').first, style: TextStyle(color: selected.contains(p.id) ? c.onInk : c.text, fontWeight: FontWeight.w600, fontSize: 14)),
              ]),
            ),
          ),
        ),
      Pressable(
        onTap: () async {
          final id = await showAddPersonSheet(context);
          if (id != null) onAdded(id);
        },
        semanticLabel: 'Add a person',
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(border: Border.all(color: c.borderSubtle), borderRadius: BorderRadius.circular(22)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.add_rounded, size: 18, color: c.brand),
            const SizedBox(width: 4),
            Text('Add person', style: TextStyle(color: c.brand, fontWeight: FontWeight.w600, fontSize: 14)),
          ]),
        ),
      ),
    ]);
  }
}

/// Record a repayment either way.
Future<void> showSettleUpSheet(BuildContext context, PeopleData person, Paise balance) =>
    _sheet<void>(context, _SettleUp(person: person, balance: balance));

class _SettleUp extends ConsumerStatefulWidget {
  const _SettleUp({required this.person, required this.balance});
  final PeopleData person;
  final Paise balance;

  @override
  ConsumerState<_SettleUp> createState() => _SettleUpState();
}

class _SettleUpState extends ConsumerState<_SettleUp> {
  late bool _theyPaid = widget.balance >= 0;
  late final _amount = TextEditingController(text: widget.balance == 0 ? '' : (widget.balance.abs() / 100).toStringAsFixed(widget.balance.abs() % 100 == 0 ? 0 : 2));

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final first = widget.person.name.split(' ').first;
    final v = double.tryParse(_amount.text.replaceAll(',', ''));
    final paise = v == null || v <= 0 ? null : rupees(v);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.screenPad, 10, Space.screenPad, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        const _Handle(),
        const SizedBox(height: 18),
        Text('Settle up with $first', style: t.titleMedium?.copyWith(fontSize: 20)),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: c.surfaceMuted, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            for (final (label, value) in [('$first paid me', true), ('I paid $first', false)])
              Expanded(
                child: Pressable(
                  onTap: () => setState(() => _theyPaid = value),
                  semanticLabel: label,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: _theyPaid == value ? c.surface : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                    child: Text(label, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: _theyPaid == value ? c.text : c.textSecondary)),
                  ),
                ),
              ),
          ]),
        ),
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          style: t.displaySmall,
          decoration: InputDecoration(
            prefixText: '₹ ',
            prefixStyle: t.displaySmall?.copyWith(color: c.textSecondary),
            hintText: '0',
            border: InputBorder.none,
          ),
          onChanged: (_) => setState(() {}),
        ),
        Text('Record a payment made in cash, UPI or any other way. UPI repayments to you are usually matched from your bank SMS automatically.', style: t.bodySmall),
        const SizedBox(height: 20),
        SheetButton(
          label: paise == null ? 'Enter an amount' : 'Record ${formatInr(paise)}',
          onTap: paise == null
              ? null
              : () async {
                  await ref.read(splitsRepositoryProvider).recordSettlement(personId: widget.person.id, amount: _theyPaid ? paise : -paise);
                  if (context.mounted) Navigator.of(context).pop();
                },
        ),
      ]),
    );
  }
}
