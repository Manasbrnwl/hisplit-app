import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/money.dart';
import '../../core/reminder_message.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../data/splits_repository.dart';
import '../../platform/gmail_sender.dart';
import '../../theme/tokens.dart';
import '../../widgets/avatar.dart';
import '../../widgets/pressable.dart';
import '../people/people_sheets.dart';

/// How a reminder left the phone, so the caller can confirm it.
enum ReminderSent { gmail, share }

/// Review-before-send: the user sees the exact email, can edit the note,
/// and nothing goes out until they tap Send.
class ReminderScreen extends ConsumerStatefulWidget {
  const ReminderScreen({super.key, required this.person});
  final PeopleData person;

  @override
  ConsumerState<ReminderScreen> createState() => _ReminderScreenState();
}

class _ReminderScreenState extends ConsumerState<ReminderScreen> {
  late final _to = TextEditingController(text: widget.person.email ?? '');
  late final _note = TextEditingController();
  final _upi = TextEditingController();
  final _upiFocus = FocusNode();
  bool _upiLoaded = false;
  bool _noteSet = false;
  bool _busy = false;
  String? _error;

  String get _first => widget.person.name.split(' ').first;

  @override
  void dispose() {
    _to.dispose();
    _note.dispose();
    _upi.dispose();
    _upiFocus.dispose();
    super.dispose();
  }

  ReminderMessage _compose({required Paise amount, required List<LedgerLine> items, String? senderName}) {
    final vpa = _upi.text.trim().toLowerCase();
    final hasVpa = vpa.contains('@');
    return composeReminder(
      note: _note.text,
      amount: amount,
      items: items,
      senderName: senderName,
      senderVpa: hasVpa ? vpa : null,
      payLink: hasVpa ? upiPayLink(vpa: vpa, payeeName: senderName ?? 'Hisplit', amount: amount, note: 'Hisplit') : null,
    );
  }

  Future<void> _remember({required Paise amount, required String channel}) async {
    final repo = ref.read(splitsRepositoryProvider);
    final email = _to.text.trim().toLowerCase();
    if (looksLikeEmail(email) && email != widget.person.email) await repo.updatePerson(widget.person.id, email: email);
    if (_upi.text.trim().contains('@')) await ref.read(settingsRepositoryProvider).setValue(myUpiIdKey, _upi.text.trim().toLowerCase());
    await repo.recordReminder(personId: widget.person.id, amount: amount, channel: channel);
  }

  Future<void> _sendGmail(Paise amount, List<LedgerLine> items) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Also asks for send access if this account was connected for backup only.
      final account = await ref.read(gmailAccountProvider.notifier).connect();
      if (account == null) return; // backed out of Google's picker
      final m = _compose(amount: amount, items: items, senderName: account.displayName);
      await ref.read(gmailSenderProvider).send(account, to: _to.text.trim(), subject: m.subject, text: m.text, html: m.html);
      await _remember(amount: amount, channel: 'gmail');
      HapticFeedback.mediumImpact();
      if (mounted) Navigator.of(context).pop(ReminderSent.gmail);
    } on GmailException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Something went wrong sending that. Try again, or share it another way.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share(Paise amount, List<LedgerLine> items) async {
    final m = _compose(amount: amount, items: items, senderName: ref.read(gmailAccountProvider).value?.displayName);
    final res = await SharePlus.instance.share(ShareParams(text: m.text, subject: m.subject));
    if (res.status != ShareResultStatus.success) return;
    await _remember(amount: amount, channel: 'share');
    if (mounted) Navigator.of(context).pop(ReminderSent.share);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final amount = ref.watch(balancesProvider).value?[widget.person.id] ?? 0;
    final history = ref.watch(personHistoryProvider(widget.person.id)).value ?? const [];
    final account = ref.watch(gmailAccountProvider).value;
    final myUpi = ref.watch(myUpiIdProvider);

    if (!_upiLoaded && myUpi.hasValue) {
      _upiLoaded = true;
      _upi.text = myUpi.value ?? '';
    }
    if (!_noteSet && amount > 0) {
      _noteSet = true;
      _note.text = defaultReminderNote(friendFirst: _first, amount: amount);
    }

    // Worded for the friend: "you" in the email is them.
    String friendTitle(HistoryEntry h) {
      if (h.settlementId != null) return h.delta < 0 ? 'You paid back' : 'I paid you';
      return h.delta < 0 ? '${h.title} (you paid)' : h.title;
    }

    var items = openItems([for (final h in history) if (!h.isReminder) (at: h.at, title: friendTitle(h), delta: h.delta)]);
    // Only itemise when the lines add up to the balance; otherwise just the total.
    if (items.fold<int>(0, (s, l) => s + l.delta) != amount) items = const [];
    final m = _compose(amount: amount, items: items, senderName: account?.displayName);
    final hasVpa = _upi.text.trim().contains('@');
    final emailOk = looksLikeEmail(_to.text);

    final String sendLabel;
    if (_busy) {
      sendLabel = 'Sending…';
    } else if (!emailOk) {
      sendLabel = _to.text.trim().isEmpty ? 'Add $_first\'s email to send' : 'Check $_first\'s email';
    } else {
      sendLabel = account == null ? 'Connect Gmail and send' : 'Send from Gmail';
    }

    Widget divider() => Divider(height: 1, thickness: 1, color: c.borderSubtle);
    Widget label(String s) => SizedBox(width: 64, child: Text(s, style: t.bodySmall));

    return Scaffold(
      body: Column(children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 14, 0, 24),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.screenPad - 4),
                child: Row(children: [
                  CircleIconButton(icon: Icons.chevron_left_rounded, label: 'Back', onTap: () => Navigator.of(context).pop()),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.screenPad, 14, Space.screenPad, 0),
                child: Row(children: [
                  PersonAvatar(name: widget.person.name, seed: widget.person.id, size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Remind $_first', style: t.titleMedium?.copyWith(fontSize: 22)),
                      Text('This is the email $_first will get. Edit the note if you like.', style: t.bodySmall),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 18),
              // The email, as it will arrive.
              Container(
                margin: const EdgeInsets.symmetric(horizontal: Space.cardInset),
                decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.card)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 8, 8),
                    child: Row(children: [
                      label('From'),
                      Expanded(
                        child: Text(account?.email ?? 'Your Gmail', style: t.bodyMedium?.copyWith(color: account == null ? c.textSecondary : c.text), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      if (account != null)
                        TextButton(
                          onPressed: _busy ? null : () => ref.read(gmailAccountProvider.notifier).disconnect(),
                          child: const Text('Change'),
                        )
                      else
                        const SizedBox(height: 48),
                    ]),
                  ),
                  divider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Row(children: [
                      label('To'),
                      Expanded(
                        child: TextField(
                          controller: _to,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          style: t.bodyMedium,
                          decoration: InputDecoration(border: InputBorder.none, hintText: "$_first's email address", hintStyle: t.bodyMedium?.copyWith(color: c.textTertiary)),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ]),
                  ),
                  divider(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      label('Subject'),
                      Expanded(child: Text(m.subject, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600))),
                    ]),
                  ),
                  divider(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
                    child: TextField(
                      controller: _note,
                      maxLines: null,
                      textCapitalization: TextCapitalization.sentences,
                      style: t.bodyLarge,
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        suffixIcon: Icon(Icons.edit_outlined, size: 18, color: c.textSecondary),
                        suffixIconConstraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
                    child: Column(children: [
                      for (final l in items)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(children: [
                            Expanded(
                              child: Text(l.title, style: t.bodyMedium?.copyWith(color: c.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                            Text(l.delta >= 0 ? formatInr(l.delta) : '−${formatInr(-l.delta)}',
                                style: t.bodyMedium?.copyWith(color: l.delta >= 0 ? c.text : c.good, fontFeatures: const [FontFeature.tabularFigures()])),
                          ]),
                        ),
                      const SizedBox(height: 6),
                      divider(),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(children: [
                          Expanded(child: Text('Total', style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600))),
                          Text(formatInr(amount), style: t.titleMedium?.copyWith(fontSize: 20, fontFeatures: const [FontFeature.tabularFigures()])),
                        ]),
                      ),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 2, 18, 18),
                    child: hasVpa
                        ? Align(
                            alignment: Alignment.centerLeft,
                            child: ExcludeSemantics(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                                decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(12)),
                                child: Text('Pay ${formatInr(amount)} with UPI', style: TextStyle(color: c.onInk, fontWeight: FontWeight.w600, fontSize: 14)),
                              ),
                            ),
                          )
                        : Pressable(
                            onTap: () => _upiFocus.requestFocus(),
                            semanticLabel: 'Add your UPI ID to include a pay button',
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              decoration: BoxDecoration(color: c.surfaceMuted, borderRadius: BorderRadius.circular(12)),
                              child: Row(children: [
                                Icon(Icons.add_rounded, size: 18, color: c.brand),
                                const SizedBox(width: 6),
                                Expanded(child: Text('Add your UPI ID to include a pay button', style: TextStyle(color: c.brand, fontWeight: FontWeight.w600, fontSize: 14))),
                              ]),
                            ),
                          ),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.cardInset, Space.md, Space.cardInset, 0),
                child: TextField(
                  controller: _upi,
                  focusNode: _upiFocus,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: 'Your UPI ID',
                    hintText: 'you@okhdfcbank',
                    helperText: 'Goes in the pay button so $_first can pay in one tap. Saved for next time.',
                    helperMaxLines: 2,
                    filled: true,
                    fillColor: c.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.row), borderSide: BorderSide.none),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.screenPad, 18, Space.screenPad, 0),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.lock_outline_rounded, size: 16, color: c.textSecondary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'It goes from your own Gmail, so $_first sees your name. Hisplit only gets permission to send, never to read your inbox.',
                      style: t.bodySmall,
                    ),
                  ),
                ]),
              ),
            ],
          ),
        ),
        // Actions stay in thumb reach, above the keyboard.
        Container(
          padding: EdgeInsets.fromLTRB(Space.cardInset, 10, Space.cardInset, MediaQuery.paddingOf(context).bottom + 10),
          decoration: BoxDecoration(color: c.bg, border: Border(top: BorderSide(color: c.borderSubtle))),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_error != null)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: c.badSoft, borderRadius: BorderRadius.circular(14)),
                child: Semantics(liveRegion: true, child: Text(_error!, style: t.bodySmall?.copyWith(color: c.text))),
              ),
            SheetButton(label: sendLabel, onTap: _busy || !emailOk || amount <= 0 ? null : () => _sendGmail(amount, items)),
            const SizedBox(height: 4),
            TextButton(
              onPressed: _busy || amount <= 0 ? null : () => _share(amount, items),
              style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: const Text('Share another way'),
            ),
          ]),
        ),
      ]),
    );
  }
}
