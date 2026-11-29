import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/glass.dart';
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';

/// What Hisplit asks for when it opens, all in one place.
///
/// Scattering permission prompts across the app meant a user could reach the
/// Ledger with SMS off, the popup silently blocked and notifications denied,
/// and never learn why nothing worked. This says what is missing, what each
/// one buys, and lets every one of them be granted without leaving.
///
/// It never blocks: everything here is optional, the app works with none of
/// it granted, and "Not now" is a real answer. It asks once per launch.
Future<void> showPermissionsGate(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
      builder: (_) => const GlassSheet(child: _PermissionsGate()),
    );

/// One missing permission, in the user's terms rather than Android's.
@immutable
class _Ask {
  const _Ask({required this.title, required this.why, required this.cost, required this.action, required this.grant});

  final String title;
  final String why;

  /// What the user loses by leaving it off. Never a threat, just the fact.
  final String cost;
  final String action;
  final Future<void> Function() grant;
}

class _PermissionsGate extends ConsumerStatefulWidget {
  const _PermissionsGate();

  @override
  ConsumerState<_PermissionsGate> createState() => _PermissionsGateState();
}

class _PermissionsGateState extends ConsumerState<_PermissionsGate> {
  String? _busy;

  Future<void> _run(String key, Future<void> Function() action) async {
    setState(() => _busy = key);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = null);
      ref.invalidate(alertPermissionsProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final sync = ref.watch(smsSyncProvider);
    final perms = ref.watch(alertPermissionsProvider).value;
    final channel = ref.read(alertsChannelProvider);

    final asks = <_Ask>[
      if (sync.access == SmsAccess.notGranted)
        _Ask(
          title: 'Read your bank messages',
          why: 'This is the whole app: your ledger is built from the payment alerts your bank already sends you, so you never type an expense.',
          cost: 'Without it you can still add spends by hand and split them.',
          action: 'Allow',
          grant: () => ref.read(smsSyncProvider.notifier).enableAndImport(),
        ),
      if (perms != null && !perms.notifications)
        _Ask(
          title: 'Send you notifications',
          why: 'A payment lands and you are somewhere else; a bill is due; the month closes.',
          cost: 'Without it those arrive nowhere and you find them next time you open Hisplit.',
          action: 'Allow',
          grant: () async => channel.requestNotifications(),
        ),
      if (perms != null && !perms.overlay)
        _Ask(
          title: 'Show the popup over other apps',
          why: 'Split a payment the moment it happens, without leaving what you were doing.',
          cost: 'Without it a notification arrives instead, which does the same job a little later.',
          action: 'Open settings',
          grant: () => channel.openOverlaySettings(),
        ),
      if (perms != null && perms.overlayBlocked)
        _Ask(
          title: 'Let Hisplit start in the background',
          why: 'Your phone is granting the popup and then refusing to draw it. Its Auto launch setting decides that, and Android does not let apps read or change it.',
          cost: 'Until it is on, the popup only appears on the home screen and a notification covers the rest.',
          action: 'Open settings',
          grant: () => channel.openAppSettings(),
        ),
      if (perms != null && !perms.batteryUnrestricted)
        _Ask(
          title: 'Keep running in the background',
          why: 'Payments are caught while Hisplit is closed, and the 11:59 pm note needs to be on time.',
          cost: 'Without it both can be delayed by hours.',
          action: 'Open settings',
          grant: () => channel.openAppSettings(),
        ),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.screenPad, 10, Space.screenPad, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(
          child: Container(width: 36, height: 4, decoration: BoxDecoration(color: c.borderSubtle, borderRadius: BorderRadius.circular(4))),
        ),
        const SizedBox(height: 18),
        Text(asks.isEmpty ? 'Everything is set up' : 'What Hisplit needs', style: t.headlineSmall),
        const SizedBox(height: 6),
        Text(
          asks.isEmpty
              ? 'Nothing is missing. Payments are read, the popup can appear and notifications can reach you.'
              : 'Every one of these is optional and can be turned off again. Hisplit works without them; this is what each one buys.',
          style: t.bodyMedium?.copyWith(color: c.textSecondary, fontSize: 14),
        ),
        const SizedBox(height: 18),
        for (final (i, ask) in asks.indexed)
          RiseIn(
            delay: RiseIn.step(i),
            child: Container(
              margin: const EdgeInsets.only(bottom: Space.sm),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(color: c.surfaceMuted, borderRadius: BorderRadius.circular(Radii.row)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(ask.title, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(ask.why, style: t.bodySmall?.copyWith(color: c.textSecondary)),
                const SizedBox(height: 6),
                Text(ask.cost, style: t.bodySmall?.copyWith(color: c.textTertiary)),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Pressable(
                    onTap: _busy == null ? () => _run(ask.title, ask.grant) : null,
                    semanticLabel: '${ask.action}: ${ask.title}',
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(Radii.button)),
                      child: Text(
                        _busy == ask.title ? 'Opening…' : ask.action,
                        style: t.labelLarge?.copyWith(color: c.onInk),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        const SizedBox(height: 4),
        Pressable(
          onTap: () => Navigator.of(context).pop(),
          semanticLabel: asks.isEmpty ? 'Close' : 'Not now',
          child: SizedBox(
            height: 48,
            child: Center(
              child: Text(asks.isEmpty ? 'Close' : 'Not now', style: t.bodyMedium?.copyWith(color: c.textSecondary)),
            ),
          ),
        ),
      ]),
    );
  }
}
