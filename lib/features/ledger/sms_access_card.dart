import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/pressable.dart';
import 'add_cash_sheet.dart';

/// Shown before the system permission dialog. People fear an app that reads
/// their texts, so each fear gets a plain answer before they are asked.
class SmsAccessCard extends ConsumerWidget {
  const SmsAccessCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final sync = ref.watch(smsSyncProvider);

    if (sync.access == SmsAccess.unsupported) {
      return _Shell(children: [
        Text('Automatic tracking is Android-only', style: t.titleMedium),
        const SizedBox(height: 6),
        Text('iPhones don\'t let apps read SMS. Add cash and card spends with + for now; bank import for iPhone is on the roadmap.', style: t.bodySmall),
      ]);
    }

    if (sync.importing) {
      return _Shell(children: [
        Row(children: [
          SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: c.brand)),
          const SizedBox(width: 12),
          Expanded(child: Text('Reading the last 90 days of bank SMS…', style: t.bodyLarge)),
        ]),
        const SizedBox(height: 6),
        Text('This happens on your phone and takes a few seconds.', style: t.bodySmall),
      ]);
    }

    return _Shell(children: [
      Text('Track spending automatically', style: t.titleMedium),
      const SizedBox(height: 4),
      Text('Hisplit builds your ledger from bank and UPI SMS, so you never type an expense.', style: t.bodySmall),
      const SizedBox(height: 14),
      const _Promise(icon: Icons.phone_android_rounded, text: 'Read on this phone. Never uploaded.'),
      const _Promise(icon: Icons.chat_bubble_outline_rounded, text: 'Only bank sender IDs. OTPs and personal chats are skipped.'),
      const _Promise(icon: Icons.lock_outline_rounded, text: 'Read-only. Hisplit can never move your money.'),
      const SizedBox(height: 16),
      Pressable(
        onTap: () async {
          final added = await ref.read(smsSyncProvider.notifier).enableAndImport();
          if (!context.mounted) return;
          final msg = added == null ? 'SMS access was not allowed. You can turn it on any time.' : 'Added $added transactions from the last 90 days';
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        },
        child: Container(
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(Radii.button)),
          child: Text('Allow SMS access', style: t.labelLarge?.copyWith(color: c.onInk)),
        ),
      ),
      Center(
        child: TextButton(
          onPressed: () => showAddCashSheet(context),
          style: TextButton.styleFrom(foregroundColor: c.text, minimumSize: const Size(48, 48)),
          child: const Text('Add a cash expense instead', style: TextStyle(fontWeight: FontWeight.w600)),
        ),
      ),
    ]);
  }
}

class _Shell extends StatelessWidget {
  const _Shell({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      decoration: BoxDecoration(color: context.colors.surface, borderRadius: BorderRadius.circular(Radii.tile)),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      ),
    );
  }
}

class _Promise extends StatelessWidget {
  const _Promise({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: c.brandSoft, shape: BoxShape.circle),
          child: Icon(icon, size: 17, color: c.brand),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontSize: 14))),
      ]),
    );
  }
}
