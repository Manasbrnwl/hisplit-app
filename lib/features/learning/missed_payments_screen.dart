import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/bills.dart';
import '../../core/categories.dart';
import '../../core/money.dart';
import '../../core/sms_learning.dart';
import '../../data/db/database.dart';
import '../../data/ledger_repository.dart';
import '../../data/category_providers.dart';
import '../../data/providers.dart';
import '../../sms/sms_channel.dart';
import '../../sms/sms_parser.dart';
import '../../theme/tokens.dart';
import '../../widgets/glass.dart';
import '../../widgets/avatar.dart';
import '../../widgets/pressable.dart';
import '../people/people_sheets.dart';

@immutable
class MissedCandidate {
  const MissedCandidate({required this.sms, required this.amount, required this.payee, required this.direction, this.likelihood});
  final RawSms sms;
  final Paise amount; // best guess
  final String payee; // best guess
  final TxnDirection direction; // best guess
  final double? likelihood; // the classifier's P(payment), once it has examples
}

final _amountRe = RegExp(r'(?:rs\.?|inr|₹)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)', caseSensitive: false);
final _balanceBefore = RegExp(r'(bal|balance|limit|avl|available)[^0-9]{0,12}$', caseSensitive: false);
final _otp = RegExp(r'\b(otp|one[- ]time password|verification code)\b', caseSensitive: false);
// A missed payment says money moved; adverts only mention rupees.
final _moved = RegExp(r'\b(debited|credited|spent|paid|sent|received|withdrawn|transferred|deducted|purchase|txn)\b', caseSensitive: false);
// Adverts, and money that hasn't moved yet (requests, "will be debited").
final _advert = RegExp(
  r'\b(sale|offer|discount|cashback|loyalty|bonus points?|reward|voucher|coupon|order now|shop now|benefits|free|off)\b'
  r'|will be (?:debited|deducted|charged)|has requested|requested money|on approval|collect request',
  caseSensitive: false,
);
final _payeeRe =RegExp(r"\b(?:to|at|by|from)\s+([A-Za-z][A-Za-z0-9 .&'-]{1,30}?)(?=\s+(?:on|via|thru|ref|upi|for)\b|[.,;]|$)", caseSensitive: false);

/// Bank SMS from the last 30 days that mention an amount but aren't in the
/// ledger: candidates the user can teach as payments or dismiss.
final missedCandidatesProvider = FutureProvider.autoDispose<List<MissedCandidate>>((ref) async {
  final channel = ref.read(smsChannelProvider);
  if (!channel.isSupported || !await channel.hasPermission()) return const [];
  final inbox = await channel.readInbox(since: DateTime.now().subtract(const Duration(days: 30)));
  final learner = await ref.read(learningRepositoryProvider).load();
  final known = await ref.read(ledgerRepositoryProvider).knownHashes();
  final out = <MissedCandidate>[];
  for (final m in inbox) {
    if (known.contains(smsHash(m)) || _otp.hasMatch(m.body)) continue;
    if (!_moved.hasMatch(m.body) || _advert.hasMatch(m.body)) continue;
    if (SmsParser.parse(m.sender, m.body) != null) continue; // the rules took it (or set it aside)
    if (BillParser.parse(m.sender, m.body, received: m.at) != null || BillParser.paidAmount(m.body) != null) continue; // a bill
    if (learner.decide(m.sender, m.body, byRules: null) is! UseRules) continue; // already taught either way
    Paise? amount;
    for (final a in _amountRe.allMatches(m.body)) {
      if (_balanceBefore.hasMatch(m.body.substring((a.start - 20).clamp(0, a.start), a.start))) continue;
      final v = double.tryParse(a.group(1)!.replaceAll(',', ''));
      if (v != null && v > 0) {
        amount = rupees(v);
        break;
      }
    }
    if (amount == null) continue;
    final lower = m.body.toLowerCase();
    final d = RegExp(r'\b(debited|spent|paid|sent|withdrawn|purchase)\b').firstMatch(lower)?.start;
    final c = RegExp(r'\b(credited|received|deposited|refund)\b').firstMatch(lower)?.start;
    out.add(MissedCandidate(
      sms: m,
      amount: amount,
      payee: _payeeRe.firstMatch(m.body)?.group(1)?.trim() ?? '',
      direction: c != null && (d == null || c < d) ? TxnDirection.credit : TxnDirection.debit,
      likelihood: learner.nb.paymentProbability(features(m.sender, m.body)),
    ));
  }
  out.sort((a, b) {
    final byLikely = (b.likelihood ?? .5).compareTo(a.likelihood ?? .5);
    return byLikely != 0 ? byLikely : b.sms.at.compareTo(a.sms.at);
  });
  return out.take(60).toList();
});

/// One message at a time: read it, answer, the next slides in.
class MissedPaymentsScreen extends ConsumerStatefulWidget {
  const MissedPaymentsScreen({super.key});
  @override
  ConsumerState<MissedPaymentsScreen> createState() => _MissedPaymentsScreenState();
}

class _MissedPaymentsScreenState extends ConsumerState<MissedPaymentsScreen> {
  List<MissedCandidate>? _items; // a snapshot, so answering doesn't reshuffle the queue
  int _index = 0;
  int _taught = 0;
  bool _busy = false;

  Future<void> _answer(Future<bool> Function() teach) async {
    if (_busy) return;
    setState(() => _busy = true);
    final taught = await teach();
    if (!mounted) return;
    if (taught) HapticFeedback.lightImpact();
    setState(() {
      _busy = false;
      if (taught) _taught++;
      _index++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final async = ref.watch(missedCandidatesProvider);
    _items ??= async.value;
    final items = _items;
    final done = items != null && _index >= items.length;

    return Scaffold(
      body: Padding(
        padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 14, 0, MediaQuery.paddingOf(context).bottom + 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.screenPad - 4),
            child: Row(children: [
              CircleIconButton(icon: Icons.chevron_left_rounded, label: 'Back', onTap: () => Navigator.of(context).pop()),
              const Spacer(),
              if (items != null && items.isNotEmpty && !done)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text('${_index + 1} of ${items.length}', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()])),
                ),
            ]),
          ),
          if (items != null && items.isNotEmpty && !done)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.screenPad, 12, Space.screenPad, 0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(value: _index / items.length, minHeight: 4, color: c.brand, backgroundColor: c.surface),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.screenPad, 18, Space.screenPad, 14),
            child: Text(done ? 'All caught up' : 'Is this a payment?', style: t.headlineMedium),
          ),
          Expanded(
            child: items == null
                ? (async.hasError
                    ? Center(child: Text('Couldn\'t read your messages.', style: t.bodySmall))
                    : const Center(child: CircularProgressIndicator()))
                : AnimatedSwitcher(
                    duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 260),
                    switchInCurve: Motion.easeOut,
                    switchOutCurve: Curves.easeIn,
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: SlideTransition(position: Tween(begin: const Offset(.08, 0), end: Offset.zero).animate(anim), child: child),
                    ),
                    child: done
                        ? _Done(key: const ValueKey('done'), taught: _taught, reviewed: items.length)
                        : _Question(key: ValueKey(_index), m: items[_index]),
                  ),
          ),
          if (items != null && !done) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.cardInset),
              child: Row(children: [
                Expanded(
                  child: _Btn(
                    label: 'Not a payment',
                    onTap: () => _answer(() async {
                      await ref.read(learningRepositoryProvider).teachNotPaymentSms(items[_index].sms);
                      return true;
                    }),
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: _Btn(
                    label: 'It\'s a payment',
                    ink: true,
                    onTap: () => _answer(() async => await showTeachSheet(context, items[_index]) == true),
                  ),
                ),
              ]),
            ),
            TextButton(
              onPressed: () => _answer(() async => false),
              style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: c.textSecondary),
              child: const Text('Not sure, skip'),
            ),
          ],
        ]),
      ),
    );
  }
}

class _Question extends StatelessWidget {
  const _Question({super.key, required this.m});
  final MissedCandidate m;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final l = m.likelihood;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: Space.cardInset),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.card)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: c.surfaceMuted, shape: BoxShape.circle),
              child: Icon(Icons.sms_outlined, size: 19, color: c.textSecondary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(senderCore(m.sms.sender), style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                Text(DateFormat('EEE, d MMM · h:mm a').format(m.sms.at), style: t.bodySmall),
              ]),
            ),
          ]),
          const SizedBox(height: 18),
          Text.rich(_highlight(m.sms.body, m.amount, c), style: t.bodyLarge?.copyWith(height: 1.55)),
          const SizedBox(height: 18),
          Divider(height: 1, color: c.borderSubtle),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Amount found', style: t.bodySmall),
                Text(formatInr(m.amount), style: t.titleMedium?.copyWith(fontSize: 20, fontFeatures: const [FontFeature.tabularFigures()])),
              ]),
            ),
            if (l != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: l >= .5 ? c.brandSoft : c.surfaceMuted, borderRadius: BorderRadius.circular(12)),
                child: Text(
                  l >= .5 ? 'Hisplit thinks: payment' : 'Hisplit thinks: not one',
                  style: t.bodySmall?.copyWith(fontWeight: FontWeight.w600, color: l >= .5 ? c.brand : null),
                ),
              ),
          ]),
        ]),
      ),
    );
  }

  TextSpan _highlight(String sms, Paise amount, HisplitColors c) {
    for (final a in _amountRe.allMatches(sms)) {
      final v = double.tryParse(a.group(1)!.replaceAll(',', ''));
      if (v != null && rupees(v) == amount) {
        return TextSpan(children: [
          TextSpan(text: sms.substring(0, a.start)),
          TextSpan(text: a.group(0), style: TextStyle(fontWeight: FontWeight.w700, color: c.text, backgroundColor: c.brandSoft)),
          TextSpan(text: sms.substring(a.end)),
        ]);
      }
    }
    return TextSpan(text: sms);
  }
}

class _Done extends StatelessWidget {
  const _Done({super.key, required this.taught, required this.reviewed});
  final int taught;
  final int reviewed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: Space.cardInset),
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.card)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.task_alt_rounded, color: c.good, size: 32),
          const SizedBox(height: 12),
          Text(reviewed == 0 ? 'Nothing missed' : 'Thanks, that helps', style: t.titleMedium),
          const SizedBox(height: 4),
          Text(
            reviewed == 0
                ? 'Every bank message with an amount from the last 30 days is accounted for.'
                : 'Hisplit learned from $taught of $reviewed ${reviewed == 1 ? 'message' : 'messages'}. Messages like them will be read that way from now on.',
            style: t.bodySmall,
          ),
        ]),
      ),
    );
  }
}

class _Btn extends StatelessWidget {
  const _Btn({required this.label, required this.onTap, this.ink = false});
  final String label;
  final VoidCallback onTap;
  final bool ink;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      child: Container(
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: ink ? c.ink : c.surfaceMuted, borderRadius: BorderRadius.circular(Radii.button)),
        child: Text(label, style: TextStyle(color: ink ? c.onInk : c.text, fontWeight: FontWeight.w600, fontSize: 14)),
      ),
    );
  }
}

/// Confirm the values for a skipped message. Returns true when added.
Future<bool?> showTeachSheet(BuildContext context, MissedCandidate m) => showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
      builder: (sheet) => GlassSheet(child: Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom), child: _Teach(m: m))),
    );

class _Teach extends ConsumerStatefulWidget {
  const _Teach({required this.m});
  final MissedCandidate m;
  @override
  ConsumerState<_Teach> createState() => _TeachState();
}

class _TeachState extends ConsumerState<_Teach> {
  late final _amount = TextEditingController(text: (widget.m.amount / 100).toStringAsFixed(widget.m.amount % 100 == 0 ? 0 : 2));
  late final _payee = TextEditingController(text: widget.m.payee);
  late TxnDirection _dir = widget.m.direction;
  String _cat = kFallbackCategoryId;

  @override
  void dispose() {
    _amount.dispose();
    _payee.dispose();
    super.dispose();
  }

  InputDecoration _field(String label, {String? prefix, String? helper}) => InputDecoration(
        labelText: label,
        prefixText: prefix,
        helperText: helper,
        helperMaxLines: 2,
        filled: true,
        fillColor: context.colors.surfaceMuted,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final v = double.tryParse(_amount.text.replaceAll(',', ''));
    final amount = v == null || v <= 0 ? null : rupees(v);
    final ok = amount != null && _payee.text.trim().isNotEmpty;

    Widget chip<T>(String label, T value, T group, ValueChanged<T> on) => ChoiceChip(
          label: Text(label),
          selected: value == group,
          showCheckmark: false,
          labelStyle: TextStyle(color: value == group ? c.onInk : c.text, fontWeight: FontWeight.w600),
          selectedColor: c.ink,
          backgroundColor: c.surfaceMuted,
          side: BorderSide.none,
          shape: const StadiumBorder(),
          materialTapTargetSize: MaterialTapTargetSize.padded,
          onSelected: (_) => setState(() => on(value)),
        );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.screenPad, 10, Space.screenPad, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: c.borderSubtle, borderRadius: BorderRadius.circular(4)))),
        const SizedBox(height: 18),
        Text('Add this payment', style: t.titleMedium?.copyWith(fontSize: 20)),
        const SizedBox(height: 4),
        Text('Check the amount and name. Hisplit will read messages like this the same way from now on.', style: t.bodySmall),
        const SizedBox(height: 16),
        Wrap(spacing: 8, children: [
          chip('Money spent', TxnDirection.debit, _dir, (v) => _dir = v),
          chip('Money received', TxnDirection.credit, _dir, (v) => _dir = v),
        ]),
        const SizedBox(height: 12),
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          decoration: _field('Amount', prefix: '₹ ', helper: 'Use the payment amount, not the balance.'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _payee,
          textCapitalization: TextCapitalization.words,
          decoration: _field(_dir == TxnDirection.debit ? 'Paid to' : 'Received from', helper: 'Copy it as written in the message, so Hisplit can find it next time.'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
        Text('Category', style: t.bodySmall),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in ref.watch(categoriesProvider).active) chip(k.name, k.id, _cat, (v) => _cat = v),
        ]),
        const SizedBox(height: 20),
        SheetButton(
          label: amount == null ? 'Enter the amount' : (_payee.text.trim().isEmpty ? 'Add who it was' : 'Add ${formatInr(amount)}'),
          onTap: ok
              ? () async {
                  await ref.read(learningRepositoryProvider).teachPayment(sms: widget.m.sms, amount: amount, payee: _payee.text, direction: _dir, category: _cat);
                  HapticFeedback.mediumImpact();
                  if (context.mounted) Navigator.of(context).pop(true);
                }
              : null,
        ),
      ]),
    );
  }
}
