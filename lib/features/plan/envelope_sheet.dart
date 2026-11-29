import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/category_providers.dart';
import '../../core/envelopes.dart';
import '../../core/money.dart';
import '../../data/plan_providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/category_disc.dart';
import '../../widgets/glass.dart';
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';

/// One category's limit and what has gone against it.
class EnvelopeTile extends ConsumerWidget {
  const EnvelopeTile({super.key, required this.envelope, required this.daysLeft});

  final Envelope envelope;
  final int daysLeft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final cat = ref.watch(categoriesProvider).byId(envelope.category);

    // Colour is backed by words on every row, so hue is never the only
    // carrier of "you are over".
    final (tint, note) = switch (envelope.state) {
      EnvelopeState.over => (c.bad, 'Over by ${formatInr(-envelope.left)}'),
      EnvelopeState.tight => (
          c.warn,
          envelope.dailyPace(daysLeft) == null
              ? '${formatInr(envelope.left)} left'
              : '${formatInr(envelope.left)} left · ${formatInr(envelope.dailyPace(daysLeft)!)} a day',
        ),
      EnvelopeState.fine => (
          c.good,
          envelope.limit == 0
              ? 'No limit set'
              : envelope.dailyPace(daysLeft) == null
                  ? '${formatInr(envelope.left)} left'
                  : '${formatInr(envelope.left)} left · ${formatInr(envelope.dailyPace(daysLeft)!)} a day',
        ),
    };

    return Pressable(
      onTap: () => showEnvelopeSheet(context, envelope),
      semanticLabel: '${cat.name}, ${formatInr(envelope.spent)} of ${formatInr(envelope.limit)} spent. $note',
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.row)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Row(children: [
                CategoryDisc(category: cat, size: 26),
                const SizedBox(width: 9),
                Flexible(child: Text(cat.name, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis)),
                if (envelope.estimated) ...[
                  const SizedBox(width: 6),
                  Icon(Icons.auto_awesome_rounded, size: 13, color: c.textTertiary),
                ],
              ]),
            ),
            const SizedBox(width: 8),
            Text(
              envelope.limit == 0 ? formatInr(envelope.spent) : '${formatInr(envelope.spent)} / ${formatInr(envelope.limit)}',
              style: t.bodyMedium?.copyWith(color: c.textSecondary, fontSize: 13),
            ),
          ]),
          const SizedBox(height: 10),
          AnimatedBar(value: envelope.used, color: tint),
          const SizedBox(height: 8),
          Text(note, style: t.bodySmall?.copyWith(color: envelope.over ? c.bad : c.textSecondary)),
        ]),
      ),
    );
  }
}

Future<void> showEnvelopeSheet(BuildContext context, Envelope envelope) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
      builder: (sheet) => GlassSheet(
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
          child: _EnvelopeSheet(envelope: envelope),
        ),
      ),
    );

class _EnvelopeSheet extends ConsumerStatefulWidget {
  const _EnvelopeSheet({required this.envelope});
  final Envelope envelope;

  @override
  ConsumerState<_EnvelopeSheet> createState() => _EnvelopeSheetState();
}

class _EnvelopeSheetState extends ConsumerState<_EnvelopeSheet> {
  late final _amount = TextEditingController(
    text: widget.envelope.limit == 0 ? '' : (widget.envelope.limit / 100).round().toString(),
  );
  bool _saving = false;

  Paise? get _paise {
    final v = double.tryParse(_amount.text.replaceAll(',', ''));
    return v == null || v < 0 ? null : rupees(v);
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final limit = _paise;
    if (limit == null || _saving) return;
    setState(() => _saving = true);
    await ref.read(planRepositoryProvider).setLimit(
          month: ref.read(planMonthProvider),
          category: widget.envelope.category,
          limit: limit,
        );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final e = widget.envelope;
    final limit = _paise ?? e.limit;
    // The consequence of the number being typed, restated as it changes.
    final consequence = limit <= 0
        ? 'No limit: this category just gets tracked.'
        : e.spent > limit
            ? 'Already ${formatInr(e.spent - limit)} over this limit.'
            : '${formatInr(limit - e.spent)} would be left for the rest of the month.';

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.screenPad, 10, Space.screenPad, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(
          child: Container(width: 36, height: 4, decoration: BoxDecoration(color: c.borderSubtle, borderRadius: BorderRadius.circular(4))),
        ),
        const SizedBox(height: 18),
        Text(ref.watch(categoriesProvider).byId(e.category).name, style: t.headlineSmall),
        const SizedBox(height: 4),
        Text(
          e.userSet
              ? 'Your limit for this month.'
              // Nothing spent and nothing proposed: this is a limit the user
              // is starting from scratch, so calling it a proposal would be
              // claiming a history that does not exist.
              : e.limit == 0 && e.spent == 0
                  ? 'Nothing spent here yet. Say what it should cost this month.'
                  : e.estimated
                      ? 'Proposed from the little history Hisplit has so far — worth a look.'
                      : 'Proposed from what you usually spend here.',
          style: t.bodyMedium?.copyWith(color: c.textSecondary, fontSize: 14),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _amount,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
          onChanged: (_) => setState(() {}),
          style: t.headlineMedium,
          decoration: InputDecoration(
            prefixText: '₹ ',
            prefixStyle: t.headlineMedium?.copyWith(color: c.textSecondary),
            filled: true,
            fillColor: c.surfaceMuted,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 10),
        AnimatedSwitcher(
          duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 150),
          child: Text(
            consequence,
            key: ValueKey(consequence),
            style: t.bodySmall?.copyWith(color: e.spent > limit && limit > 0 ? c.warn : c.textSecondary),
          ),
        ),
        const SizedBox(height: 20),
        InkButton(label: _saving ? 'Setting…' : 'Set the limit', onTap: _save),
        if (e.userSet) ...[
          const SizedBox(height: 8),
          Pressable(
            onTap: () async {
              await ref.read(planRepositoryProvider).clearLimit(
                    month: ref.read(planMonthProvider),
                    category: e.category,
                  );
              if (context.mounted) Navigator.of(context).pop();
            },
            semanticLabel: 'Go back to the proposed limit',
            child: SizedBox(
              height: 44,
              child: Center(
                child: Text(
                  'Go back to what Hisplit proposes',
                  style: t.bodyMedium?.copyWith(color: c.textSecondary),
                ),
              ),
            ),
          ),
        ],
      ]),
    );
  }
}
