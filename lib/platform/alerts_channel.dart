import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/settings_repository.dart';

/// What the live popup or a notification asked the app to do on open.
@immutable
class LaunchAction {
  const LaunchAction({required this.action, required this.sender, required this.at});
  final String action; // "split"
  final String sender;
  final DateTime at;
}

/// A choice the user made on the native popup or its notification while the
/// app was not running, waiting to be written to the ledger.
@immutable
class PopupDecision {
  const PopupDecision({required this.sender, required this.at, this.category, this.keepAsMine = false});

  final String sender;
  final DateTime at;

  /// A category the user picked on the popup, as a [SpendCategory] id.
  final String? category;

  /// They tapped "Mine" — this payment is not to be split.
  final bool keepAsMine;
}

/// Bridge to the native popup, budget nudges and their permissions
/// (MainActivity.kt, Budget.kt, PaymentOverlay.kt). No-ops off Android.
class AlertsChannel {
  const AlertsChannel();
  static const _m = MethodChannel('hisplit/alerts');

  bool get isSupported => !kIsWeb && Platform.isAndroid;

  Future<bool> canDrawOverlays() async => isSupported && (await _m.invokeMethod<bool>('canDrawOverlays') ?? false);
  Future<void> openOverlaySettings() async {
    if (isSupported) await _m.invokeMethod<void>('openOverlaySettings');
  }

  Future<bool> notificationsAllowed() async => isSupported && (await _m.invokeMethod<bool>('notificationsAllowed') ?? false);
  Future<bool> requestNotifications() async => isSupported && (await _m.invokeMethod<bool>('requestNotifications') ?? false);

  /// Battery optimisation is off for Hisplit (always true before Android 6).
  Future<bool> batteryUnrestricted() async => !isSupported || (await _m.invokeMethod<bool>('batteryUnrestricted') ?? true);
  Future<void> openAppSettings() async {
    if (isSupported) await _m.invokeMethod<void>('openAppSettings');
  }

  /// Hands the native side today's ledger-accurate spend and the settings, so
  /// nudges and the popup stay correct while the app is closed.
  Future<void> syncBudget({required AlertSettings settings, required int spentToday}) async {
    if (!isSupported) return;
    await _m.invokeMethod<void>('syncBudget', {
      'budgetPaise': settings.dailyBudget,
      'spentTodayPaise': spentToday,
      'popupsEnabled': settings.popupsEnabled,
      'popupMinPaise': settings.popupMinimum,
      'nudgesEnabled': settings.nudgesEnabled,
    });
  }

  /// When the system last refused to draw the popup over another app, or
  /// null if it never has. The skin's own "auto launch" gate is not readable,
  /// so a refusal is the only evidence there is.
  Future<DateTime?> overlayBlockedAt() async {
    if (!isSupported) return null;
    final ms = await _m.invokeMethod<int>('overlayBlockedAt') ?? 0;
    return ms == 0 ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// Hands native the category list and the merchant keywords so the popup
  /// can offer a category picker with the right one already chosen. Dart
  /// stays the single source of truth; native only looks things up.
  Future<void> syncCategories({required Map<String, String> labels, required Map<String, List<String>> keywords}) async {
    if (!isSupported) return;
    await _m.invokeMethod<void>('syncCategories', {'labels': labels, 'keywords': keywords});
  }

  /// Choices the user made on the native popup or its notification while the
  /// app was closed: a category they picked, or "keep as mine".
  ///
  /// Native cannot write to the ledger, so it parks the decision against the
  /// message that caused it and Dart applies it on the next sync. Taking
  /// them clears them.
  Future<List<PopupDecision>> takeDecisions() async {
    if (!isSupported) return const [];
    final raw = await _m.invokeListMethod<Object?>('takeDecisions');
    if (raw == null) return const [];
    return [
      for (final r in raw)
        if (r is Map)
          PopupDecision(
            sender: r['sender'] as String? ?? '',
            at: DateTime.fromMillisecondsSinceEpoch((r['date'] as num?)?.toInt() ?? 0),
            category: r['category'] as String?,
            keepAsMine: r['mine'] as bool? ?? false,
          ),
    ];
  }

  /// Parks the month-end wrap with the native side, which shows it on the
  /// 1st. Composed here because the plan lives in Dart; delivered there
  /// because the app will not be open at 9 am on the 1st.
  Future<void> syncMonthWrap({required String month, required String title, required String body}) async {
    if (!isSupported) return;
    await _m.invokeMethod<void>('syncMonthWrap', {'month': month, 'title': title, 'body': body});
  }

  Future<LaunchAction?> takeLaunchAction() async {
    if (!isSupported) return null;
    final m = await _m.invokeMapMethod<String, Object?>('takeLaunchAction');
    if (m == null) return null;
    return LaunchAction(
      action: m['action']! as String,
      sender: m['sender']! as String,
      at: DateTime.fromMillisecondsSinceEpoch((m['date']! as num).toInt()),
    );
  }
}
