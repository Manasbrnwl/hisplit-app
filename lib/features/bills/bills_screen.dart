import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/bills.dart';
import '../../core/money.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/glass.dart';
import '../../widgets/avatar.dart';
import '../../widgets/pressable.dart';
import '../people/people_sheets.dart';

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

int _daysUntil(DateTime due) => DateTime.utc(due.year, due.month, due.day).difference(DateTime.utc(_today().year, _today().month, _today().day)).inDays;

/// "today", "tomorrow", "in 5 days", "3 days late".
String whenDue(DateTime due) {
  final d = _daysUntil(due);
  if (d == 0) return 'due today';
  if (d == 1) return 'due tomorrow';
  if (d > 1) return 'in $d days';
  if (d == -1) return '1 day late';
  return '${-d} days late';
}

/// Everything coming up: card statements, premiums, SIPs, EMIs, autopays,
/// read from reminder SMS, plus bills the user adds.
class BillsScreen extends ConsumerWidget {
  const BillsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final bills = ref.watch(billsProvider).value;
    final today = _today();

    final open = (bills ?? const <Bill>[]).where((b) => b.status == BillStatus.due).toList();
    final overdue = open.where((b) => b.dueDate.isBefore(today)).toList();
    final week = open.where((b) => !b.dueDate.isBefore(today) && _daysUntil(b.dueDate) <= 7).toList();
    final later = open.where((b) => _daysUntil(b.dueDate) > 7).toList();
    final paid = (bills ?? const <Bill>[]).where((b) => b.status == BillStatus.paid).toList().reversed.toList();
    final next30 = open.where((b) => _daysUntil(b.dueDate) <= 30);
    final total30 = next30.fold<int>(0, (a, b) => a + b.amountPaise);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showAddBillSheet(context),
        backgroundColor: c.ink,
        foregroundColor: c.onInk,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add a bill', style: TextStyle(fontWeight: FontWeight.w600)),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 14, 0, 110),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.screenPad - 4),
            child: Row(children: [
              CircleIconButton(icon: Icons.chevron_left_rounded, label: 'Back', onTap: () => Navigator.of(context).pop()),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.screenPad, 14, Space.screenPad, 16),
            child: Text('Upcoming bills', style: t.headlineMedium),
          ),
          if (bills == null)
            const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))
          else if (open.isEmpty && paid.isEmpty)
            const _Empty()
          else ...[
            _Summary(total: total30, count: next30.length, next: open.where((b) => !b.dueDate.isBefore(today)).firstOrNull, overdue: overdue.length),
            if (overdue.isNotEmpty) ...[
              _Heading('Overdue', color: c.bad),
              for (final b in overdue) _BillRow(bill: b),
            ],
            if (week.isNotEmpty) ...[
              const _Heading('Next 7 days'),
              for (final b in week) _BillRow(bill: b),
            ],
            if (later.isNotEmpty) ...[
              const _Heading('Later'),
              for (final b in later) _BillRow(bill: b),
            ],
            if (paid.isNotEmpty) ...[
              const _Heading('Paid recently'),
              for (final b in paid.take(8)) _BillRow(bill: b),
            ],
          ],
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.total, required this.count, required this.next, required this.overdue});
  final Paise total;
  final int count;
  final Bill? next;
  final int overdue;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final dim = c.onInk.withValues(alpha: .72);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: Space.cardInset),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(Radii.card)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Due in the next 30 days', style: t.bodySmall?.copyWith(color: dim)),
        const SizedBox(height: 4),
        Text(formatInr(total), style: t.displaySmall?.copyWith(color: c.onInk, fontFeatures: const [FontFeature.tabularFigures()])),
        const SizedBox(height: 4),
        Text(
          count == 0 ? 'Nothing due' : '$count ${count == 1 ? 'bill' : 'bills'}${next == null ? '' : ' · next: ${next!.title}, ${whenDue(next!.dueDate)}'}',
          style: t.bodySmall?.copyWith(color: dim),
        ),
        if (overdue > 0) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: c.bad.withValues(alpha: .18), borderRadius: BorderRadius.circular(12)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.error_outline_rounded, size: 15, color: c.bad),
              const SizedBox(width: 6),
              Text('$overdue overdue', style: TextStyle(color: c.bad, fontWeight: FontWeight.w600, fontSize: 13)),
            ]),
          ),
        ],
      ]),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(Space.screenPad, 24, Space.screenPad, 10),
        child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: color))),
      );
}

class _BillRow extends StatelessWidget {
  const _BillRow({required this.bill});
  final Bill bill;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final kind = BillKind.fromId(bill.kind);
    final paid = bill.status == BillStatus.paid;
    final late = !paid && bill.dueDate.isBefore(_today());
    final title = bill.ref == null ? bill.title : '${bill.title} ••${bill.ref}';
    final sub = [
      if (paid) 'Paid' else whenDue(bill.dueDate),
      DateFormat('EEE, d MMM').format(bill.dueDate),
      if (!paid && bill.minDuePaise != null) 'min ${formatInr(bill.minDuePaise!)}',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.cardInset, 0, Space.cardInset, Space.sm),
      child: Pressable(
        onTap: () => showBillSheet(context, bill),
        semanticLabel: '$title, ${formatInr(bill.amountPaise)}, $sub',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.row)),
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: paid ? c.goodSoft : (late ? c.badSoft : c.brandSoft), shape: BoxShape.circle),
              child: Icon(paid ? Icons.check_rounded : kind.icon, size: 20, color: paid ? c.good : (late ? c.bad : c.brand)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: t.bodyLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(sub, style: t.bodySmall?.copyWith(color: late ? c.bad : null), maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
            const SizedBox(width: 8),
            Text(
              formatInr(bill.amountPaise),
              style: t.bodyLarge?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
                color: paid ? c.textSecondary : c.text,
                decoration: paid ? TextDecoration.lineThrough : null,
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: Space.cardInset),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.card)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.event_available_outlined, size: 32, color: c.brand),
        const SizedBox(height: 12),
        Text('No bills coming up', style: t.titleMedium),
        const SizedBox(height: 6),
        Text(
          'Hisplit spots credit card statements, insurance premiums, SIPs, EMIs and autopays in your bank SMS. '
          'Rent, school fees or anything else, add it yourself.',
          style: t.bodySmall,
        ),
      ]),
    );
  }
}

// ── Detail ─────────────────────────────────────────────────────────────────

Future<void> showBillSheet(BuildContext context, Bill bill) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
      builder: (_) => GlassSheet(child: _BillSheet(bill: bill)),
    );

class _BillSheet extends ConsumerWidget {
  const _BillSheet({required this.bill});
  final Bill bill;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final repo = ref.read(billsRepositoryProvider);
    final paid = bill.status == BillStatus.paid;
    final kind = BillKind.fromId(bill.kind);
    Future<void> act(Future<void> Function() f) async {
      await f();
      HapticFeedback.lightImpact();
      if (context.mounted) Navigator.of(context).pop();
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.screenPad, 10, Space.screenPad, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: c.borderSubtle, borderRadius: BorderRadius.circular(4)))),
        const SizedBox(height: 18),
        Text('${kind.label}${bill.ref == null ? '' : ' ••${bill.ref}'}', style: t.bodySmall),
        Text(bill.title, style: t.titleMedium?.copyWith(fontSize: 20)),
        const SizedBox(height: 10),
        Text(formatInr(bill.amountPaise), style: t.displaySmall?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        const SizedBox(height: 4),
        Text(
          [
            paid ? 'Paid' : 'Due ${DateFormat('EEEE, d MMMM').format(bill.dueDate)} (${whenDue(bill.dueDate)})',
            if (bill.minDuePaise != null) 'Minimum ${formatInr(bill.minDuePaise!)}',
            if (bill.repeat != BillRepeat.none) 'Repeats ${bill.repeat.name}',
          ].join(' · '),
          style: t.bodySmall,
        ),
        if (bill.rawSms != null) ...[
          const SizedBox(height: 18),
          Text('From this SMS', style: t.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: c.surfaceMuted, borderRadius: BorderRadius.circular(14)),
            child: Text(bill.rawSms!, style: t.bodySmall?.copyWith(color: c.text, height: 1.45)),
          ),
        ],
        const SizedBox(height: 20),
        SheetButton(
          label: paid ? 'Not paid yet' : 'Mark as paid',
          onTap: () => act(() => paid ? repo.markDue(bill) : repo.markPaid(bill)),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: () => act(() => bill.manual ? repo.delete(bill) : repo.dismiss(bill)),
          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: c.bad),
          child: Text(bill.manual ? 'Delete this bill' : 'Not a bill'),
        ),
      ]),
    );
  }
}

// ── Add ────────────────────────────────────────────────────────────────────

Future<void> showAddBillSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
      builder: (sheet) => GlassSheet(child: Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom), child: const _AddBill())),
    );

class _AddBill extends ConsumerStatefulWidget {
  const _AddBill();
  @override
  ConsumerState<_AddBill> createState() => _AddBillState();
}

class _AddBillState extends ConsumerState<_AddBill> {
  final _title = TextEditingController();
  final _amount = TextEditingController();
  DateTime? _due;
  BillKind _kind = BillKind.other;
  BillRepeat _repeat = BillRepeat.monthly;

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    super.dispose();
  }

  InputDecoration _field(String label, {String? hint, String? prefix}) => InputDecoration(
        labelText: label,
        hintText: hint,
        prefixText: prefix,
        filled: true,
        fillColor: context.colors.surfaceMuted,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      );

  Widget _chips<T>(List<(String, T)> options, T value, ValueChanged<T> onPick) {
    final c = context.colors;
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final (label, v) in options)
        ChoiceChip(
          label: Text(label),
          selected: value == v,
          showCheckmark: false,
          labelStyle: TextStyle(color: value == v ? c.onInk : c.text, fontWeight: FontWeight.w600),
          selectedColor: c.ink,
          backgroundColor: c.surfaceMuted,
          side: BorderSide.none,
          shape: const StadiumBorder(),
          materialTapTargetSize: MaterialTapTargetSize.padded,
          onSelected: (_) => setState(() => onPick(v)),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final v = double.tryParse(_amount.text.replaceAll(',', ''));
    final amount = v == null || v <= 0 ? null : rupees(v);
    final ok = _title.text.trim().isNotEmpty && amount != null && _due != null;
    final blocker = _title.text.trim().isEmpty
        ? 'Name the bill'
        : amount == null
            ? 'Enter the amount'
            : _due == null
                ? 'Pick the due date'
                : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.screenPad, 10, Space.screenPad, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: context.colors.borderSubtle, borderRadius: BorderRadius.circular(4)))),
        const SizedBox(height: 18),
        Text('Add a bill', style: t.titleMedium?.copyWith(fontSize: 20)),
        const SizedBox(height: 16),
        TextField(
          controller: _title,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: _field('What is it?', hint: 'Rent, school fees, LIC premium'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          decoration: _field('Amount', prefix: '₹ '),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        Pressable(
          onTap: () async {
            final now = DateTime.now();
            final picked = await showDatePicker(context: context, firstDate: DateTime(now.year - 1), lastDate: DateTime(now.year + 5), initialDate: _due ?? now);
            if (picked != null) setState(() => _due = picked);
          },
          semanticLabel: _due == null ? 'Pick the due date' : 'Due ${DateFormat('d MMMM yyyy').format(_due!)}, change',
          child: InputDecorator(
            decoration: _field('Due date'),
            child: Text(_due == null ? 'Pick a date' : DateFormat('EEE, d MMMM yyyy').format(_due!), style: t.bodyLarge),
          ),
        ),
        const SizedBox(height: 16),
        Text('Repeats', style: t.bodySmall),
        const SizedBox(height: 8),
        _chips<BillRepeat>(const [('One time', BillRepeat.none), ('Monthly', BillRepeat.monthly), ('Yearly', BillRepeat.yearly)], _repeat, (v) => _repeat = v),
        const SizedBox(height: 16),
        Text('Type', style: t.bodySmall),
        const SizedBox(height: 8),
        _chips<BillKind>([for (final k in BillKind.values) (k.label, k)], _kind, (v) => _kind = v),
        const SizedBox(height: 22),
        SheetButton(
          label: blocker ?? 'Add bill',
          onTap: ok
              ? () async {
                  await ref.read(billsRepositoryProvider).addManual(title: _title.text, kind: _kind, amount: amount, due: _due!, repeat: _repeat);
                  if (context.mounted) Navigator.of(context).pop();
                }
              : null,
        ),
      ]),
    );
  }
}

/// Home's entry point: the next bill, or nothing when none are coming up.
class BillsHomeCard extends ConsumerWidget {
  const BillsHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final bills = ref.watch(billsProvider).value ?? const <Bill>[];
    final open = bills.where((b) => b.status == BillStatus.due && _daysUntil(b.dueDate) <= 30).toList();
    final next = open.firstOrNull;
    final late = open.where((b) => b.dueDate.isBefore(_today())).length;
    final sub = next == null
        ? 'Card dues, premiums, SIPs and EMIs from your SMS'
        : '${next.title} · ${formatInr(next.amountPaise)} · ${whenDue(next.dueDate)}';

    return Pressable(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BillsScreen())),
      semanticLabel: 'Upcoming bills. ${open.length} due in 30 days. $sub',
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.row)),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: late > 0 ? c.badSoft : c.brandSoft, shape: BoxShape.circle),
            child: Icon(Icons.event_note_outlined, size: 20, color: late > 0 ? c.bad : c.brand),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(open.isEmpty ? 'Upcoming bills' : '${open.length} ${open.length == 1 ? 'bill' : 'bills'} due${late > 0 ? ' · $late overdue' : ''}',
                  style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600, color: late > 0 ? c.bad : null)),
              Text(sub, style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: c.textTertiary),
        ]),
      ),
    );
  }
}
