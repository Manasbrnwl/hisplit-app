import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/categories.dart';
import '../../core/money.dart';
import '../../data/db/database.dart';
import '../../data/category_providers.dart';
import '../../data/providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/pressable.dart';
import '../split/split_screen.dart';

/// The in-app version of the live popup, for when the app is already open.
/// The over-other-apps version is native: android/.../PaymentOverlay.kt.
Future<void> showLivePaymentSheet(BuildContext context, Txn txn) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x73080810),
    sheetAnimationStyle: AnimationStyle(duration: Motion.enter, curve: Motion.drawer, reverseDuration: const Duration(milliseconds: 240)),
    builder: (_) => _LivePaymentSheet(txn: txn),
  );
}

class _LivePaymentSheet extends ConsumerStatefulWidget {
  const _LivePaymentSheet({required this.txn});
  final Txn txn;

  @override
  ConsumerState<_LivePaymentSheet> createState() => _LivePaymentSheetState();
}

class _LivePaymentSheetState extends ConsumerState<_LivePaymentSheet> {
  static const _sheetBg = Color(0xFF121216);
  static const _glow = Color(0xFFFF7A1A);

  /// Starts on what the parser worked out, so the common case costs no taps
  /// and only a wrong guess needs correcting.
  late String _category = widget.txn.category;

  Future<void> _pick(String c) async {
    if (c == _category) return;
    setState(() => _category = c);
    // Saved on the tap, not on the way out: the popup can be dismissed by a
    // swipe or by its own 15-second timeout, and the choice should survive.
    await ref.read(ledgerRepositoryProvider).setCategory(widget.txn.id, c);
  }

  @override
  Widget build(BuildContext context) {
    final txn = widget.txn;
    final t = Theme.of(context).textTheme;
    final summary = ref.watch(todaySummaryProvider).value;
    final repo = ref.read(ledgerRepositoryProvider);
    final overBy = summary == null ? 0 : -summary.left;
    final white60 = Colors.white.withValues(alpha: .62);
    final source = txn.source == TxnSource.manual ? 'your cash entry' : 'your ${txn.bank ?? 'bank'} SMS';

    void close(String? message) {
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      if (message != null) messenger.showSnackBar(SnackBar(content: Text(message)));
    }

    return SafeArea(
      minimum: const EdgeInsets.all(8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(34),
        child: Container(
          color: _sheetBg,
          child: Stack(children: [
            // The one dark, glowing moment in an otherwise light app.
            Positioned(
              left: -40,
              right: -40,
              top: -190,
              height: 300,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(colors: [_glow.withValues(alpha: .75), _glow.withValues(alpha: .18), _glow.withValues(alpha: 0)], stops: const [0, .55, 1]),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 36, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4))),
                const SizedBox(height: 18),
                _Chip(text: 'Detected from $source'),
                const SizedBox(height: 18),
                Text('You paid ${txn.payee}', style: t.bodyLarge?.copyWith(color: Colors.white.withValues(alpha: .82), fontWeight: FontWeight.w500, fontSize: 16)),
                const SizedBox(height: 2),
                Text(formatInr(txn.amountPaise), style: t.displaySmall?.copyWith(color: Colors.white, fontSize: 56)),
                const SizedBox(height: 8),
                if (overBy > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: const Color(0x2EFF5B2E), borderRadius: BorderRadius.circular(20)),
                    child: Text('${formatInr(overBy)} over today\'s budget', style: const TextStyle(color: Color(0xFFFFA07F), fontWeight: FontWeight.w600, fontSize: 13)),
                  ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .06),
                    border: Border.all(color: Colors.white.withValues(alpha: .08)),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(children: [
                    _Row(k: 'Category', v: ref.watch(categoriesProvider).byId(_category).name, color: white60, divider: txn.accountMask != null),
                    if (txn.accountMask != null) _Row(k: 'Paid from', v: '${txn.bank ?? 'Account'} ••${txn.accountMask}', color: white60),
                  ]),
                ),
                const SizedBox(height: 10),
                _CategoryStrip(selected: _category, categories: ref.watch(categoriesProvider), onPick: _pick),
                const SizedBox(height: 14),
                Pressable(
                  onTap: () async {
                    // Pending first, so backing out of the split keeps it on Home.
                    await repo.setSplitState(txn.id, SplitState.pending);
                    if (!context.mounted) return;
                    final nav = Navigator.of(context);
                    nav.pop();
                    nav.push(MaterialPageRoute<void>(builder: (_) => SplitScreen(txn: txn)));
                  },
                  child: Container(
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [BoxShadow(color: _glow.withValues(alpha: .55), blurRadius: 24, offset: const Offset(0, 8), spreadRadius: -8)],
                    ),
                    child: Text('Split this bill', style: t.labelLarge?.copyWith(color: const Color(0xFF0B0B0F), fontSize: 16)),
                  ),
                ),
                const SizedBox(height: 8),
                Pressable(
                  onTap: () async {
                    await repo.setSplitState(txn.id, SplitState.dismissed);
                    close(null);
                  },
                  child: Container(
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .08),
                      border: Border.all(color: Colors.white.withValues(alpha: .12)),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text('Keep as mine', style: t.labelLarge?.copyWith(color: Colors.white)),
                  ),
                ),
                TextButton(
                  onPressed: () => close(null),
                  style: TextButton.styleFrom(foregroundColor: Colors.white.withValues(alpha: .7), minimumSize: const Size(88, 48)),
                  child: const Text('Dismiss', style: TextStyle(fontSize: 14)),
                ),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.verified_user_outlined, size: 14, color: Colors.white.withValues(alpha: .55)),
                  const SizedBox(width: 6),
                  Text('Read on this phone. Never uploaded.', style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: .55))),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .1),
        border: Border.all(color: Colors.white.withValues(alpha: .14)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500)),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.k, required this.v, required this.color, this.divider = false});
  final String k;
  final String v;
  final Color color;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: divider ? BoxDecoration(border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: .08)))) : null,
      child: Row(children: [
        Expanded(child: Text(k, style: TextStyle(color: color, fontSize: 14))),
        Text(v, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
      ]),
    );
  }
}

/// Category chips on the popup, scrolled to the selected one.
///
/// A picker rather than a link to a detail screen: correcting a category is
/// the single most common thing someone wants to do the moment they see a
/// payment, and it should not cost a navigation.
class _CategoryStrip extends StatelessWidget {
  const _CategoryStrip({required this.selected, required this.categories, required this.onPick});

  final String selected;
  final CategorySet categories;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    // Selected first, so the current answer is always in view without the
    // strip having to scroll itself.
    final current = categories.byId(selected);
    final ordered = [current, ...categories.active.where((c) => c.id != selected)];
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: ordered.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final c = ordered[i];
          final on = c.id == selected;
          return Semantics(
            selected: on,
            button: true,
            label: c.name,
            child: Pressable(
              onTap: () => onPick(c.id),
              child: AnimatedContainer(
                duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 160),
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: on ? Colors.white : Colors.white.withValues(alpha: .08),
                  border: Border.all(color: Colors.white.withValues(alpha: on ? 0 : .12)),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  c.name,
                  style: TextStyle(
                    color: on ? const Color(0xFF0B0B0F) : Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
