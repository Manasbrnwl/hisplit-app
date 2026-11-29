import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/backup_schedule.dart';
import '../../core/csv_export.dart';
import '../../data/backup_controller.dart';
import '../../data/category_providers.dart';
import '../../data/providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/avatar.dart';
import '../../widgets/pressable.dart';
import '../alerts/alerts_sheet.dart';
import '../categories/categories_screen.dart';
import '../learning/missed_payments_screen.dart';
import '../privacy/privacy_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: ListView(
        padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 14, 0, 40),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.screenPad - 4),
            child: Row(children: [
              CircleIconButton(icon: Icons.chevron_left_rounded, label: 'Back', onTap: () => Navigator.of(context).pop()),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.screenPad, 14, Space.screenPad, 18),
            child: Text('Settings', style: t.headlineMedium),
          ),
          const _BackupCard(),
          const SizedBox(height: Space.md),
          const _ExportCard(),
          const SizedBox(height: Space.md),
          const _TeachCard(),
          const SizedBox(height: Space.md),
          _Row(icon: Icons.notifications_none_rounded, label: 'Budget & alerts', onTap: () => showAlertsSheet(context)),
          const SizedBox(height: Space.sm),
          _Row(
            icon: Icons.sell_outlined,
            label: 'Categories',
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CategoriesScreen())),
          ),
          const SizedBox(height: Space.sm),
          _Row(
            icon: Icons.shield_outlined,
            label: 'Privacy policy',
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PrivacyScreen())),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.screenPad, 24, Space.screenPad, 0),
            child: Text('Hisplit keeps your data on this phone. There are no Hisplit servers.', style: t.bodySmall, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(horizontal: Space.cardInset),
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        decoration: BoxDecoration(color: context.colors.surface, borderRadius: BorderRadius.circular(Radii.card)),
        child: child,
      );
}

class _BackupCard extends ConsumerWidget {
  const _BackupCard();

  static String _ago(DateTime at) {
    final d = DateTime.now().difference(at);
    if (d.inMinutes < 1) return 'just now';
    if (d.inHours < 1) return '${d.inMinutes} min ago';
    if (d.inDays < 1) return '${d.inHours} h ago';
    return DateFormat('d MMM, h:mm a').format(at);
  }

  static String _size(int bytes) => bytes < 1024 * 1024 ? '${(bytes / 1024).ceil()} KB' : '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final s = ref.watch(backupControllerProvider);
    final ctl = ref.read(backupControllerProvider.notifier);
    final remote = s.remote;

    Future<void> restore() async {
      final when = remote == null ? 'your Drive backup' : 'the backup from ${DateFormat('d MMM, h:mm a').format(remote.modified)}';
      final yes = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Restore from Drive?'),
          content: Text('Everything on this phone is replaced with $when. A copy of what\'s here now is kept on the phone, just in case.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Restore')),
          ],
        ),
      );
      if (yes != true) return;
      if (await ctl.restore() && context.mounted) {
        HapticFeedback.mediumImpact();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Restored. Your ledger, people and splits are back.')));
      }
    }

    Future<void> delete() async {
      final yes = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Delete the Drive backup?'),
          content: const Text('Only the copy in Google Drive is deleted. Everything on this phone stays.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Keep')),
            TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Delete')),
          ],
        ),
      );
      if (yes == true) await ctl.deleteRemote();
    }

    return _Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: remote != null ? c.goodSoft : c.surfaceMuted, shape: BoxShape.circle),
            child: Icon(remote != null ? Icons.cloud_done_outlined : Icons.cloud_off_outlined, size: 20, color: remote != null ? c.good : c.textSecondary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Backup', style: t.titleMedium),
              Semantics(
                liveRegion: true,
                child: Text(
                  s.busy ?? (remote != null ? 'Backed up ${_ago(remote.modified)} · ${_size(remote.bytes)}' : 'Not backed up yet'),
                  style: t.bodySmall,
                ),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Text(
          'Your ledger, people and splits, saved to a private Hisplit folder in your own Google Drive. '
          'Hisplit can\'t see anything else in your Drive.',
          style: t.bodySmall,
        ),
        if (s.email != null) ...[
          const SizedBox(height: 6),
          Text(s.email!, style: t.bodySmall?.copyWith(color: c.text, fontWeight: FontWeight.w600)),
        ],
        if (s.error != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: c.badSoft, borderRadius: BorderRadius.circular(14)),
            child: Text(s.error!, style: t.bodySmall?.copyWith(color: c.text)),
          ),
        ],
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: _Button(label: s.busy ?? 'Back up now', ink: true, onTap: s.busy != null ? null : ctl.backUpNow),
          ),
          const SizedBox(width: Space.sm),
          Expanded(child: _Button(label: 'Restore', onTap: s.busy != null ? null : restore)),
        ]),
        // A backup is only as fresh as the day it was taken, so a restore
        // can leave the ledger short of recent payments. The messages are
        // still in the inbox; this reads them again. Deduped on smsHash.
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final added = await ref.read(smsSyncProvider.notifier).reimportInbox();
              messenger.showSnackBar(SnackBar(
                content: Text(added == 0
                    ? 'Nothing missing — your ledger already has every message from the last 90 days.'
                    : 'Added $added ${added == 1 ? 'payment' : 'payments'} the ledger was missing.'),
              ));
            },
            style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 44), foregroundColor: c.textSecondary),
            child: const Text('Re-read my inbox'),
          ),
        ),
        const SizedBox(height: 6),
        Text('Back up automatically', style: t.bodyLarge),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final f in BackupFrequency.values)
            ChoiceChip(
              label: Text(f.label),
              selected: s.frequency == f,
              showCheckmark: false,
              labelStyle: TextStyle(color: s.frequency == f ? c.onInk : c.text, fontWeight: FontWeight.w600),
              selectedColor: c.ink,
              backgroundColor: c.surfaceMuted,
              side: BorderSide.none,
              shape: const StadiumBorder(),
              materialTapTargetSize: MaterialTapTargetSize.padded,
              onSelected: (_) => ctl.setFrequency(f),
            ),
        ]),
        const SizedBox(height: 8),
        Text(s.frequency.detail, style: t.bodySmall),
        const SizedBox(height: 4),
        // When it last ran and when the next one is due. A backup nobody can
        // date is a backup nobody can rely on.
        Text(s.schedule.summary, style: t.bodySmall?.copyWith(color: c.textSecondary)),
        if (s.schedule.warning case final w?) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: c.warnSoft, borderRadius: BorderRadius.circular(14)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.error_outline_rounded, size: 17, color: c.warn),
              const SizedBox(width: 9),
              Expanded(child: Text(w, style: t.bodySmall?.copyWith(color: c.text))),
            ]),
          ),
        ],
        if (remote != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: s.busy != null ? null : delete,
              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 44), foregroundColor: c.bad),
              child: const Text('Delete backup from Drive'),
            ),
          ),
      ]),
    );
  }
}

enum _Range {
  month('This month'),
  quarter('3 months'),
  all('Everything');

  const _Range(this.label);
  final String label;

  DateTime from(DateTime now) => switch (this) {
        _Range.month => DateTime(now.year, now.month),
        _Range.quarter => DateTime(now.year, now.month - 2),
        _Range.all => DateTime(2000),
      };
}

class _ExportCard extends ConsumerStatefulWidget {
  const _ExportCard();
  @override
  ConsumerState<_ExportCard> createState() => _ExportCardState();
}

class _ExportCardState extends ConsumerState<_ExportCard> {
  _Range _range = _Range.month;
  bool _busy = false;

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final now = DateTime.now();
      final rows = await ref.read(ledgerRepositoryProvider).range(_range.from(now), now.add(const Duration(days: 1)));
      if (rows.isEmpty) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nothing to export for that period.')));
        return;
      }
      final name = 'hisplit-${_range.name}-${DateFormat('yyyy-MM-dd').format(now)}.csv';
      final file = File('${(await getTemporaryDirectory()).path}/$name');
      await file.writeAsString(transactionsCsv(rows, categories: ref.read(categoriesProvider)), flush: true);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'text/csv')], subject: 'Hisplit ledger (${_range.label.toLowerCase()})'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return _Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Export', style: t.titleMedium),
        const SizedBox(height: 4),
        Text('Your ledger as a CSV for Excel or Google Sheets.', style: t.bodySmall),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final r in _Range.values)
            ChoiceChip(
              label: Text(r.label),
              selected: _range == r,
              showCheckmark: false,
              labelStyle: TextStyle(color: _range == r ? c.onInk : c.text, fontWeight: FontWeight.w600),
              selectedColor: c.ink,
              backgroundColor: c.surfaceMuted,
              side: BorderSide.none,
              shape: const StadiumBorder(),
              materialTapTargetSize: MaterialTapTargetSize.padded,
              onSelected: (_) => setState(() => _range = r),
            ),
        ]),
        const SizedBox(height: 14),
        _Button(label: _busy ? 'Preparing…' : 'Export CSV', onTap: _busy ? null : _export),
      ]),
    );
  }
}

class _Button extends StatelessWidget {
  const _Button({required this.label, required this.onTap, this.ink = false});
  final String label;
  final VoidCallback? onTap;
  final bool ink;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final enabled = onTap != null;
    final bg = ink ? (enabled ? c.ink : c.borderSubtle) : c.surfaceMuted;
    final fg = ink ? (enabled ? c.onInk : c.textSecondary) : (enabled ? c.text : c.textSecondary);
    return Pressable(
      onTap: onTap,
      child: Container(
        height: 50,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Radii.button)),
        child: Text(label, style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 15)),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.cardInset),
      child: Pressable(
        onTap: onTap,
        semanticLabel: label,
        child: Container(
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.row)),
          child: Row(children: [
            Icon(icon, size: 21, color: c.text),
            const SizedBox(width: 14),
            Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyLarge)),
            Icon(Icons.chevron_right_rounded, color: c.textTertiary),
          ]),
        ),
      ),
    );
  }
}

/// What Hisplit has learned from the user's corrections, and the way to teach more.
class _TeachCard extends ConsumerWidget {
  const _TeachCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final s = ref.watch(learningStatsProvider).value;
    final learned = s == null || s.isEmpty
        ? 'Nothing yet. Fix an entry, or tell Hisplit about a payment it missed.'
        : [
            if (s.payments > 0) '${s.payments} payment ${s.payments == 1 ? 'format' : 'formats'}',
            if (s.notPayments > 0) '${s.notPayments} to skip',
            if (s.merchants > 0) '${s.merchants} ${s.merchants == 1 ? 'merchant' : 'merchants'}',
          ].join(' · ');
    return _Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: c.brandSoft, shape: BoxShape.circle),
            child: Icon(Icons.auto_awesome_outlined, size: 20, color: c.brand),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Teach Hisplit', style: t.titleMedium),
              Text(learned, style: t.bodySmall),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Text('Hisplit learns from your corrections on this phone: which messages to skip, how to read new formats, and which category each merchant belongs to.', style: t.bodySmall),
        const SizedBox(height: 14),
        _Button(
          label: 'Review missed payments',
          ink: true,
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MissedPaymentsScreen())),
        ),
        if (s != null && !s.isEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 44), foregroundColor: c.textSecondary),
              onPressed: () async {
                final yes = await showDialog<bool>(
                  context: context,
                  builder: (d) => AlertDialog(
                    title: const Text('Forget what Hisplit learned?'),
                    content: const Text('Your ledger stays as it is. New messages are read with the built-in rules only.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
                      TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Forget')),
                    ],
                  ),
                );
                if (yes == true) await ref.read(learningRepositoryProvider).forgetAll();
              },
              child: const Text('Forget what it learned'),
            ),
          ),
      ]),
    );
  }
}
