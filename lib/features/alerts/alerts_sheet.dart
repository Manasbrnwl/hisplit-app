import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../data/providers.dart';
import '../../data/settings_repository.dart';
import '../../theme/tokens.dart';
import '../../widgets/glass.dart';
import '../../widgets/pressable.dart';

/// Daily budget and alert settings. Opened from the bell and the budget card.
Future<void> showAlertsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
    builder: (_) => const GlassSheet(child: _AlertsSheet()),
  );
}

class _AlertsSheet extends ConsumerStatefulWidget {
  const _AlertsSheet();

  @override
  ConsumerState<_AlertsSheet> createState() => _AlertsSheetState();
}

class _AlertsSheetState extends ConsumerState<_AlertsSheet> {
  final _budget = TextEditingController();
  AlertSettings? _s;

  static const _minimums = [0, 10000, 20000, 50000, 100000];

  @override
  void dispose() {
    _budget.dispose();
    super.dispose();
  }

  Future<void> _save(AlertSettings s) async {
    setState(() => _s = s);
    await ref.read(settingsRepositoryProvider).save(s);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final loaded = ref.watch(settingsProvider).value;
    final perms = ref.watch(alertPermissionsProvider).value;
    final s = _s ??= loaded;
    if (s == null) return const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()));
    if (_budget.text.isEmpty) _budget.text = '${s.dailyBudget ~/ 100}';

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.screenPad, 10, Space.screenPad, 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: c.borderSubtle, borderRadius: BorderRadius.circular(4)))),
          const SizedBox(height: 18),
          Text('Budget & alerts', style: t.titleMedium?.copyWith(fontSize: 20)),
          const SizedBox(height: 18),
          Text('Daily budget', style: t.bodySmall),
          TextField(
            controller: _budget,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: t.displaySmall,
            decoration: InputDecoration(
              prefixText: '₹ ',
              prefixStyle: t.displaySmall?.copyWith(color: c.textSecondary),
              border: InputBorder.none,
              suffixIcon: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextButton(
                  onPressed: () {
                    final v = int.tryParse(_budget.text);
                    if (v == null || v <= 0) return;
                    FocusScope.of(context).unfocus();
                    _save(s.copyWith(dailyBudget: rupees(v)));
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Daily budget set to ${formatInr(rupees(v))}')));
                  },
                  style: TextButton.styleFrom(foregroundColor: c.brand, minimumSize: const Size(64, 48)),
                  child: const Text('Save', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          ),
          Divider(color: c.borderSubtle, height: 28),
          _Toggle(
            title: 'Pop up when I pay',
            subtitle: 'Over any app, the moment a payment SMS lands, so you can split it on the spot.',
            value: s.popupsEnabled,
            onChanged: (v) => _save(s.copyWith(popupsEnabled: v)),
          ),
          if (s.popupsEnabled) ...[
            const SizedBox(height: 4),
            Text('Only for payments of at least', style: t.bodySmall),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final m in _minimums)
                ChoiceChip(
                  label: Text(m == 0 ? 'Any amount' : formatInr(m)),
                  selected: s.popupMinimum == m,
                  showCheckmark: false,
                  labelStyle: TextStyle(color: s.popupMinimum == m ? c.onInk : c.text, fontWeight: FontWeight.w600),
                  selectedColor: c.ink,
                  backgroundColor: c.surfaceMuted,
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: (_) => _save(s.copyWith(popupMinimum: m)),
                ),
            ]),
            if (perms != null && !perms.overlay)
              _PermissionRow(
                text: 'In the list that opens, tap Hisplit and turn on "Allow display over other apps".',
                action: 'Open settings',
                onTap: () => ref.read(alertsChannelProvider).openOverlaySettings(),
              ),
          ],
          Divider(color: c.borderSubtle, height: 28),
          _Toggle(
            title: 'Budget nudges',
            subtitle: 'A heads-up when you cross today\'s budget, and a short note at 11:59 pm when you stay under it.',
            value: s.nudgesEnabled,
            onChanged: (v) => _save(s.copyWith(nudgesEnabled: v)),
          ),
          if (s.nudgesEnabled && perms != null && !perms.notifications)
            _PermissionRow(
              text: 'Notifications are off for Hisplit.',
              action: 'Allow',
              onTap: () async {
                await ref.read(alertsChannelProvider).requestNotifications();
                ref.invalidate(alertPermissionsProvider);
              },
            ),
          if (perms != null && ref.read(alertsChannelProvider).isSupported) ...[
            Divider(color: c.borderSubtle, height: 28),
            Text('Keep Hisplit running', style: t.bodyLarge),
            const SizedBox(height: 2),
            Text(
              'Payments are caught even when Hisplit is closed. These keep the 11:59 pm note on time and '
              'let Hisplit start again after your phone restarts.',
              style: t.bodySmall,
            ),
            // Granted, and still refused: the only honest thing is to name
            // the setting that actually decides it.
            if (perms.overlayBlocked)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: c.warnSoft, borderRadius: BorderRadius.circular(Radii.row)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Your phone blocked the popup', style: t.bodyLarge?.copyWith(color: c.warn, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(
                    'Permission is granted, but the system still refused to draw it over another app. '
                    'Turn on Auto launch below; without it the popup only appears on the home screen. '
                    'Until then a notification arrives instead, so no payment is missed.',
                    style: t.bodySmall?.copyWith(color: c.warn),
                  ),
                ]),
              ),
            if (!perms.batteryUnrestricted)
              _PermissionRow(
                text: 'In the page that opens: Battery usage → Allow background activity. Then turn on Allow auto launch.',
                action: 'Open settings',
                onTap: () => ref.read(alertsChannelProvider).openAppSettings(),
              )
            else
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(children: [
                  Icon(Icons.check_circle_rounded, size: 18, color: c.good),
                  const SizedBox(width: 8),
                  Expanded(child: Text('Battery: unrestricted', style: t.bodySmall?.copyWith(color: c.text))),
                  // Android can't report OEM auto-launch, so the way there stays one tap away.
                  TextButton(
                    onPressed: () => ref.read(alertsChannelProvider).openAppSettings(),
                    child: const Text('Auto launch'),
                  ),
                ]),
              ),
          ],
        ]),
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({required this.title, required this.subtitle, required this.value, required this.onChanged});
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: t.bodyLarge),
      subtitle: Padding(padding: const EdgeInsets.only(top: 2), child: Text(subtitle, style: t.bodySmall)),
      value: value,
      onChanged: onChanged,
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({required this.text, required this.action, required this.onTap});
  final String text;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      decoration: BoxDecoration(color: c.brandSoft, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Expanded(child: Text(text, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.text))),
        Pressable(
          onTap: onTap,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(12)),
            child: Text(action, style: TextStyle(color: c.onInk, fontWeight: FontWeight.w600, fontSize: 14)),
          ),
        ),
      ]),
    );
  }
}
