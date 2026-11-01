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
