import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/privacy_policy.dart';
import '../../data/providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/avatar.dart';
import '../../widgets/pressable.dart';
import '../settings/settings_screen.dart';

/// Privacy at a glance: every worry a new user has about handing over bank
/// SMS gets a visual answer, top to bottom in the order people ask them.
/// The full policy (for Play and Google review) sits at the end.
class PrivacyScreen extends ConsumerWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: ListView(
        padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 14, 0, 48),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.screenPad - 4),
            child: Row(children: [
              CircleIconButton(icon: Icons.chevron_left_rounded, label: 'Back', onTap: () => Navigator.of(context).pop()),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.screenPad, 14, Space.screenPad, 16),
            child: Text('Your privacy', style: t.headlineMedium),
          ),
          const _Hero(),
          const _Section('What Hisplit reads'),
          const _ReadsSkips(),
          const _Section('Leaves your phone only when you tap'),
          const _LeavesPhone(),
          const _Section('What Hisplit can\'t do'),
          const _CantDo(),
          const _Section('Why it asks for permissions'),
          const _Permissions(),
          const _Section('You\'re in control'),
          const _Controls(),
          const _FullPolicy(),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(Space.screenPad, 28, Space.screenPad, 12),
        child: Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
      );
}

/// The promise, in one look.
class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: Space.cardInset),
      clipBehavior: Clip.antiAlias,
      // Deep brand blue in both themes: dark mode's lighter blue is too faint under white text.
      decoration: BoxDecoration(color: const Color(0xFF2130E8), borderRadius: BorderRadius.circular(Radii.card)),
      child: Stack(children: [
        Positioned(
          right: -90,
          top: -120,
          child: Container(
            width: 260,
            height: 260,
            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0x8C8CA0FF), Color(0x008CA0FF)])),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: .16), shape: BoxShape.circle),
              child: const Icon(Icons.verified_user_outlined, color: Colors.white, size: 26),
            ),
            const SizedBox(height: 16),
            Text('Your money data stays on your phone.', style: t.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w600, height: 1.2)),
            const SizedBox(height: 8),
            Text(
              'Hisplit has no servers, so there\'s nowhere for your data to go.',
              style: t.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: .82)),
            ),
            const SizedBox(height: 18),
            const Wrap(spacing: 8, runSpacing: 8, children: [
              _HeroPill(Icons.cloud_off_outlined, 'No servers'),
              _HeroPill(Icons.block_rounded, 'No ads'),
              _HeroPill(Icons.money_off_rounded, 'Never sold'),
              _HeroPill(Icons.visibility_off_outlined, 'No tracking'),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _HeroPill extends StatelessWidget {
  const _HeroPill(this.icon, this.label);
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .14), borderRadius: BorderRadius.circular(17)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: Colors.white),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
        ]),
      );
}

/// Reads vs skips, side by side, so "will it read my chats?" is answered at once.
class _ReadsSkips extends StatelessWidget {
  const _ReadsSkips();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.cardInset),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: _ListTile(
              title: 'Reads',
              icon: Icons.check_rounded,
              tint: c.goodSoft,
              ink: c.good,
              items: const ['Bank & card alerts', 'UPI payment SMS', 'Payments you add'],
            ),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: _ListTile(
              title: 'Skips',
              icon: Icons.close_rounded,
              tint: c.badSoft,
              ink: c.bad,
              items: const ['Personal chats', 'OTPs & passwords', 'Offers & ads'],
            ),
          ),
        ]),
      ),
    );
  }
}

class _ListTile extends StatelessWidget {
  const _ListTile({required this.title, required this.icon, required this.tint, required this.ink, required this.items});
  final String title;
  final IconData icon;
  final Color tint;
  final Color ink;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      label: '$title: ${items.join(', ')}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.tile)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
              child: Icon(icon, size: 17, color: ink),
            ),
            const SizedBox(width: 8),
            Text(title, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 12),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Container(width: 5, height: 5, decoration: BoxDecoration(color: ink, shape: BoxShape.circle)),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(item, style: t.bodyMedium)),
              ]),
            ),
        ]),
      ),
    );
  }
}

/// The only three ways anything leaves the phone, each tied to a tap.
class _LeavesPhone extends StatelessWidget {
  const _LeavesPhone();

  @override
  Widget build(BuildContext context) {
    return const Column(children: [
      _Way(
        icon: Icons.mail_outline_rounded,
        title: 'Payment reminders',
        line: 'Sent from your own Gmail. Hisplit can send, never read your inbox.',
      ),
      _Way(
        icon: Icons.cloud_outlined,
        title: 'Backup',
        line: 'To a private Hisplit folder in your Google Drive. It can\'t see your other files.',
      ),
      _Way(
        icon: Icons.ios_share_rounded,
        title: 'Export & share',
        line: 'A CSV or message goes only to the app you pick.',
      ),
    ]);
  }
}

class _Way extends StatelessWidget {
  const _Way({required this.icon, required this.title, required this.line});
  final IconData icon;
  final String title;
  final String line;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(Space.cardInset, 0, Space.cardInset, Space.sm),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.row)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(color: c.brandSoft, shape: BoxShape.circle),
          child: Icon(icon, size: 20, color: c.brand),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(line, style: t.bodySmall),
          ]),
        ),
      ]),
    );
  }
}

class _CantDo extends StatelessWidget {
  const _CantDo();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    const items = [
      (Icons.sms_outlined, 'Send SMS'),
      (Icons.account_balance_outlined, 'Move your money'),
      (Icons.inbox_outlined, 'Read your email'),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.cardInset),
      child: Row(children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: Space.sm),
          Expanded(
            child: Semantics(
              container: true,
              label: 'Can\'t ${items[i].$2.toLowerCase()}',
              excludeSemantics: true,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
                decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.tile)),
                child: Column(children: [
                  Stack(clipBehavior: Clip.none, children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: c.surfaceMuted, shape: BoxShape.circle),
                      child: Icon(items[i].$1, size: 21, color: c.textSecondary),
                    ),
                    Positioned(
                      right: -4,
                      bottom: -4,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(color: c.bad, shape: BoxShape.circle, border: Border.all(color: c.surface, width: 2)),
                        child: const Icon(Icons.close_rounded, size: 12, color: Colors.white),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  Text(items[i].$2, style: t.bodySmall?.copyWith(color: c.text, fontWeight: FontWeight.w600), textAlign: TextAlign.center),
                ]),
              ),
            ),
          ),
        ],
      ]),
    );
  }
}

class _Permissions extends StatelessWidget {
  const _Permissions();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    const rows = [
      (Icons.sms_outlined, 'SMS', 'To track spends from bank alerts, without typing'),
      (Icons.picture_in_picture_alt_outlined, 'Display over apps', 'For the "you just paid" popup with Split'),
      (Icons.notifications_none_rounded, 'Notifications', 'Budget nudges, nothing promotional'),
      (Icons.restart_alt_rounded, 'Run at startup', 'Keeps the 11:59 pm note after a restart'),
      (Icons.wifi_rounded, 'Internet', 'Only for reminders and backup'),
    ];
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: Space.cardInset),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.card)),
      child: Column(children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) Divider(height: 1, color: c.borderSubtle),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(children: [
              Icon(rows[i].$1, size: 21, color: c.text),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(rows[i].$2, style: t.bodyLarge),
                  Text(rows[i].$3, style: t.bodySmall),
                ]),
              ),
            ]),
          ),
        ],
      ]),
    );
  }
}

class _Controls extends ConsumerWidget {
  const _Controls();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(children: [
      _Action(
        icon: Icons.cloud_outlined,
        label: 'Manage or delete your backup',
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
      ),
      _Action(
        icon: Icons.key_off_outlined,
        label: 'Remove Hisplit\'s Google access',
        external: true,
        onTap: () => launchUrl(Uri.parse('https://myaccount.google.com/permissions'), mode: LaunchMode.externalApplication),
      ),
      _Action(
        icon: Icons.tune_rounded,
        label: 'Turn permissions on or off',
        external: true,
        onTap: () => ref.read(alertsChannelProvider).openAppSettings(),
      ),
    ]);
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap, this.external = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool external;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.cardInset, 0, Space.cardInset, Space.sm),
      child: Pressable(
        onTap: onTap,
        semanticLabel: label,
        child: Container(
          height: 58,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.row)),
          child: Row(children: [
            Icon(icon, size: 21, color: c.text),
            const SizedBox(width: 14),
            Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyLarge)),
            Icon(external ? Icons.open_in_new_rounded : Icons.chevron_right_rounded, size: external ? 18 : 24, color: c.textTertiary),
          ]),
        ),
      ),
    );
  }
}

/// The complete text, for anyone who wants every word (and for reviewers).
class _FullPolicy extends StatelessWidget {
  const _FullPolicy();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(Space.cardInset, 20, Space.cardInset, 0),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.card)),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          title: Text('Read the full policy', style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
          subtitle: Text('Updated $privacyUpdated', style: t.bodySmall),
          children: [
            for (final (heading, body) in privacySections) ...[
              const SizedBox(height: 14),
              Text(heading, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(body, style: t.bodyMedium?.copyWith(height: 1.5, color: c.textSecondary)),
            ],
          ],
        ),
      ),
    );
  }
}
