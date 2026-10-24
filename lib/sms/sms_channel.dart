import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

@immutable
class RawSms {
  const RawSms({required this.sender, required this.body, required this.at});
  final String sender;
  final String body;
  final DateTime at;

  static RawSms fromMap(Map<Object?, Object?> m) => RawSms(
        sender: m['address']! as String,
        body: m['body']! as String,
        at: DateTime.fromMillisecondsSinceEpoch((m['date']! as num).toInt()),
      );
}

/// Bridge to the Android SMS receiver and inbox (see MainActivity.kt).
/// On iOS and in tests every call is a safe no-op: iOS cannot read SMS.
class SmsChannel {
  const SmsChannel();

  static const _methods = MethodChannel('hisplit/sms');
  static const _events = EventChannel('hisplit/sms/events');

  bool get isSupported => !kIsWeb && Platform.isAndroid;

  Future<bool> hasPermission() async => isSupported && (await _methods.invokeMethod<bool>('hasPermission') ?? false);

  Future<bool> requestPermission() async => isSupported && (await _methods.invokeMethod<bool>('requestPermission') ?? false);

  Future<List<RawSms>> readInbox({required DateTime since}) async {
    if (!isSupported) return const [];
    final rows = await _methods.invokeListMethod<Map<Object?, Object?>>('readInbox', {'sinceMillis': since.millisecondsSinceEpoch});
    return [for (final r in rows ?? const <Map<Object?, Object?>>[]) RawSms.fromMap(r)];
  }

  Future<List<RawSms>> drainPending() async {
    if (!isSupported) return const [];
    final rows = await _methods.invokeListMethod<Map<Object?, Object?>>('drainPending');
    return [for (final r in rows ?? const <Map<Object?, Object?>>[]) RawSms.fromMap(r)];
  }

  Stream<RawSms> incoming() {
    if (!isSupported) return const Stream.empty();
    return _events.receiveBroadcastStream().map((e) => RawSms.fromMap(e as Map<Object?, Object?>));
  }
}
