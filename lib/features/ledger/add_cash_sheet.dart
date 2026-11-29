import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../data/category_providers.dart';
import '../../data/providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/glass.dart';
import '../../widgets/pressable.dart';

Future<void> showAddCashSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
    builder: (_) => const GlassSheet(child: _AddCash()),
  );
}

class _AddCash extends ConsumerStatefulWidget {
  const _AddCash();

  @override
  ConsumerState<_AddCash> createState() => _AddCashState();
}

class _AddCashState extends ConsumerState<_AddCash> {
  final _amount = TextEditingController();
  final _payee = TextEditingController();
  String _category = 'food';
  bool _saving = false;

  Paise? get _paise {
    final v = double.tryParse(_amount.text.replaceAll(',', ''));
    return v == null || v <= 0 ? null : rupees(v);
  }

  @override
  void dispose() {
    _amount.dispose();
    _payee.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = _paise;
    if (amount == null || _saving) return;
    setState(() => _saving = true);
    await ref.read(ledgerRepositoryProvider).addManual(amount: amount, payee: _payee.text, category: _category);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger.showSnackBar(SnackBar(content: Text('Added ${formatInr(amount)} cash')));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final canSave = _paise != null && !_saving;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.screenPad, 10, Space.screenPad, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: c.borderSubtle, borderRadius: BorderRadius.circular(4)))),
          const SizedBox(height: 18),
          Text('Add a cash expense', style: t.titleMedium),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            style: t.displaySmall,
            decoration: InputDecoration(
              prefixText: '₹ ',
              prefixStyle: t.displaySmall?.copyWith(color: c.textSecondary),
              hintText: '0',
              hintStyle: t.displaySmall?.copyWith(color: c.borderSubtle),
              border: InputBorder.none,
              semanticCounterText: 'Amount in rupees',
            ),
            onChanged: (_) => setState(() {}),
          ),
          TextField(
            controller: _payee,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'What was it for?',
              hintText: 'e.g. Auto to station',
              filled: true,
              fillColor: c.surfaceMuted,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, children: [
            // "People" is not offered: a spend added by hand that belongs to
            // someone else is a split, which has its own form.
            for (final cat in ref.watch(categoriesProvider).active.where((x) => x.id != 'people'))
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
                onSelected: (_) => setState(() => _category = cat.id),
              ),
          ]),
          const SizedBox(height: 20),
          Pressable(
            onTap: canSave ? _save : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: canSave ? c.ink : c.borderSubtle, borderRadius: BorderRadius.circular(18)),
              child: Text(
                _paise == null ? 'Enter an amount' : 'Add ${formatInr(_paise!)}',
                style: t.labelLarge?.copyWith(color: canSave ? c.onInk : c.textSecondary, fontSize: 16),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
