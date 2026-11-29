import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/money.dart';
import '../../data/db/database.dart';
import '../../data/category_providers.dart';
import '../../data/providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/glass.dart';
import '../../widgets/pressable.dart';
import '../split/split_screen.dart';

Future<void> showTxnDetailSheet(BuildContext context, Txn txn) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
    builder: (_) => GlassSheet(child: _TxnDetail(txn: txn)),
  );
}

class _TxnDetail extends ConsumerStatefulWidget {
  const _TxnDetail({required this.txn});
  final Txn txn;

  @override
  ConsumerState<_TxnDetail> createState() => _TxnDetailState();
}

class _TxnDetailState extends ConsumerState<_TxnDetail> {
  late String _category = widget.txn.category;
  late bool _counted = widget.txn.exclusion == TxnExclusion.none;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final x = widget.txn;
    final repo = ref.read(ledgerRepositoryProvider);
    final isCredit = x.direction == TxnDirection.credit;
    final why = switch (x.exclusion) {
      TxnExclusion.cardBillPayment => 'This is a credit-card bill payment. The card spends were already counted one by one.',
      TxnExclusion.selfTransfer => 'This looks like money moving between your own accounts.',
      TxnExclusion.repayment => 'A friend paying you back. It settles their balance, so it isn\'t counted as income.',
      TxnExclusion.none => null,
    };

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .72,
      maxChildSize: .94,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(Space.screenPad, 10, Space.screenPad, 32),
        children: [
          Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: c.borderSubtle, borderRadius: BorderRadius.circular(4)))),
          const SizedBox(height: 18),
          Text(isCredit ? 'Received from' : 'Paid to', style: t.bodySmall),
          Text(x.payee, style: t.titleMedium?.copyWith(fontSize: 20)),
          const SizedBox(height: 6),
          Text(formatInr(isCredit ? x.amountPaise : -x.amountPaise, signed: true), style: t.displaySmall?.copyWith(color: isCredit ? c.good : c.text)),
          if (x.direction == TxnDirection.debit && x.exclusion == TxnExclusion.none && x.splitId == null) ...[
            const SizedBox(height: 14),
            Pressable(
              onTap: () {
                final nav = Navigator.of(context);
                nav.pop();
                nav.push(MaterialPageRoute<void>(builder: (_) => SplitScreen(txn: x)));
              },
              child: Container(
                height: 50,
                decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(Radii.button)),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.call_split_rounded, color: c.onInk, size: 18),
                  const SizedBox(width: 8),
                  Text('Split this payment', style: TextStyle(color: c.onInk, fontWeight: FontWeight.w600, fontSize: 15)),
                ]),
              ),
            ),
          ],
          if (x.mySharePaise != null) ...[
            const SizedBox(height: 8),
            Text('Split · your share ${formatInr(x.mySharePaise!)} of ${formatInr(x.amountPaise)}', style: t.bodySmall?.copyWith(color: c.brand, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 16),
          _Meta(k: 'When', v: DateFormat('EEE, d MMM · h:mm a').format(x.occurredAt)),
          if (x.source == TxnSource.manual) const _Meta(k: 'Source', v: 'Added by you (cash)'),
          if (x.bank != null || x.accountMask != null) _Meta(k: 'Account', v: [if (x.bank != null) x.bank!, if (x.accountMask != null) '••${x.accountMask}'].join(' ')),
          if (x.vpa != null) _Meta(k: 'UPI ID', v: x.vpa!),
          if (x.refNo != null) _Meta(k: 'Reference', v: x.refNo!),
          const SizedBox(height: 18),
          Text('Category', style: t.bodyLarge),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            // The row's own category is always offered, even once archived:
            // a sheet that silently drops the answer it is showing is worse
            // than one that lets the user keep it.
            for (final cat in {...ref.watch(categoriesProvider).active, ref.watch(categoriesProvider).byId(_category)})
              ChoiceChip(
                label: Text(cat.name),
                selected: _category == cat.id,
                showCheckmark: false,
                labelStyle: TextStyle(color: _category == cat.id ? c.onInk : c.text, fontWeight: FontWeight.w600),
                selectedColor: c.ink,
                backgroundColor: c.surfaceMuted,
                side: BorderSide.none,
                shape: const StadiumBorder(),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: (_) async {
                  setState(() => _category = cat.id);
                  await repo.setCategory(x.id, cat.id);
                  // Learn the merchant: its other entries (not set by hand) follow.
                  final others = await ref.read(learningRepositoryProvider).teachCategory(x, cat.id);
                  if (others > 0 && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Also moved $others other ${x.payee} ${others == 1 ? 'entry' : 'entries'} to ${cat.name}.')));
                  }
                },
              ),
          ]),
          const SizedBox(height: 14),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text('Count in my spending', style: t.bodyLarge),
            subtitle: why != null && !_counted ? Text(why, style: t.bodySmall) : null,
            value: _counted,
            onChanged: (v) {
              setState(() => _counted = v);
              repo.setCounted(x.id, counted: v);
            },
          ),
          if (x.rawSms != null) ...[
            const SizedBox(height: 18),
            Text('Did Hisplit read this right?', style: t.bodyLarge),
            const SizedBox(height: 4),
            Text('Corrections teach Hisplit how to read messages like this, on this phone.', style: t.bodySmall),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: _TeachButton(label: 'Fix details', icon: Icons.edit_outlined, onTap: () => _fix(context, x))),
              const SizedBox(width: Space.sm),
              Expanded(child: _TeachButton(label: 'Not a payment', icon: Icons.block_rounded, danger: true, onTap: () => _notPayment(context, x))),
            ]),
            const SizedBox(height: 14),
            Text('The SMS this came from', style: t.bodyLarge),
            const SizedBox(height: 4),
            Text('From ${x.smsSender} · read on this phone, never uploaded', style: t.bodySmall),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: c.surfaceMuted, borderRadius: BorderRadius.circular(16)),
              child: Text.rich(_highlightAmount(x.rawSms!, c), style: t.bodyMedium?.copyWith(fontSize: 14, height: 1.5)),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _notPayment(BuildContext context, Txn x) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Not a payment?'),
        content: const Text('Hisplit removes this entry and skips messages like it from now on, including any already in your ledger.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Remove')),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final n = await ref.read(learningRepositoryProvider).teachNotPayment(x);
    if (context.mounted) Navigator.of(context).pop();
    messenger.showSnackBar(SnackBar(content: Text(n > 1 ? 'Removed $n entries like this. Hisplit will skip them from now on.' : 'Removed. Hisplit will skip messages like this from now on.')));
  }

  Future<void> _fix(BuildContext context, Txn x) async {
    final amount = TextEditingController(text: (x.amountPaise / 100).toStringAsFixed(x.amountPaise % 100 == 0 ? 0 : 2));
    final payee = TextEditingController(text: x.payee);
    final saved = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Fix details'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Amount', prefixText: '₹ ')),
          const SizedBox(height: 8),
          TextField(
            controller: payee,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Name', helperText: 'As written in the message', helperMaxLines: 2),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Save')),
        ],
      ),
    );
    final v = double.tryParse(amount.text.replaceAll(',', ''));
    if (saved == true && v != null && v > 0 && payee.text.trim().isNotEmpty) {
      await ref.read(learningRepositoryProvider).teachFix(x, amount: rupees(v), payee: payee.text);
      if (context.mounted) Navigator.of(context).pop();
    }
    amount.dispose();
    payee.dispose();
  }

  /// Bolds the amount inside the original message so the user can check it.
  TextSpan _highlightAmount(String sms, HisplitColors c) {
    final m = RegExp(r'(?:rs\.?|inr|₹)\s*[0-9][0-9,]*(?:\.[0-9]{1,2})?|(?<=by\s)[0-9][0-9,]*(?:\.[0-9]{1,2})?', caseSensitive: false).firstMatch(sms);
    if (m == null) return TextSpan(text: sms);
    return TextSpan(children: [
      TextSpan(text: sms.substring(0, m.start)),
      TextSpan(text: m.group(0), style: TextStyle(fontWeight: FontWeight.w700, color: c.text, backgroundColor: c.brandSoft)),
      TextSpan(text: sms.substring(m.end)),
    ]);
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.k, required this.v});
  final String k;
  final String v;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: context.colors.borderSubtle))),
      child: Row(children: [
        Expanded(child: Text(k, style: t.bodySmall?.copyWith(fontSize: 14))),
        Flexible(child: Text(v, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600, fontSize: 14), textAlign: TextAlign.right)),
      ]),
    );
  }
}

class _TeachButton extends StatelessWidget {
  const _TeachButton({required this.label, required this.icon, required this.onTap, this.danger = false});
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = danger ? c.bad : c.text;
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        height: 46,
        decoration: BoxDecoration(color: c.surfaceMuted, borderRadius: BorderRadius.circular(Radii.button)),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 17, color: fg),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 14)),
        ]),
      ),
    );
  }
}
