import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import '../core/reminder_message.dart';

/// Send-only access: Hisplit can't read, list or delete anything in the inbox.
const gmailSendScope = 'https://www.googleapis.com/auth/gmail.send';

class GmailException implements Exception {
  const GmailException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Sends mail as the user through the Gmail API, straight from the phone.
/// No Hisplit server ever sees the token or the message.
class GmailSender {
  /// Shares [signIn] with Drive backup; each feature asks for its own scope
  /// only when first used, so backing up never asks for Gmail and vice versa.
  GmailSender(this._gsi);
  final GoogleSignIn _gsi;

  Future<GoogleSignInAccount?> restore() async {
    try {
      return await _gsi.signInSilently();
    } catch (_) {
      return null;
    }
  }

  /// Opens Google's account picker and the send-only consent. Null if the
  /// user backs out. (canAccessScopes is web-only; requestScopes returns at
  /// once on Android when the scope is already granted.)
  Future<GoogleSignInAccount?> connect() async {
    try {
      final account = _gsi.currentUser ?? await _gsi.signIn();
      if (account == null) return null;
      return await _gsi.requestScopes(const [gmailSendScope]) ? account : null;
    } on PlatformException catch (e) {
      throw GmailException(_explain(e));
    } catch (_) {
      throw const GmailException(_genericSignIn);
    }
  }

  Future<void> disconnect() async {
    try {
      await _gsi.disconnect();
    } catch (_) {
      await _gsi.signOut();
    }
  }

  Future<void> send(GoogleSignInAccount account, {required String to, required String subject, required String text, required String html}) async {
    final raw = buildMime(to: to, subject: subject, text: text, html: html, fromName: account.displayName, fromEmail: account.email);
    final body = jsonEncode({'raw': base64Url.encode(utf8.encode(raw))});

    Future<http.Response> post() async => http.post(
          Uri.parse('https://gmail.googleapis.com/gmail/v1/users/me/messages/send'),
          headers: {...await account.authHeaders, 'Content-Type': 'application/json'},
          body: body,
        );

    http.Response res;
    try {
      res = await post();
      if (res.statusCode == 401) {
        // Expired token: drop the cached one and try once more.
        await account.clearAuthCache();
        res = await post();
      }
    } on PlatformException catch (e) {
      throw GmailException(_explain(e));
    } catch (_) {
      throw const GmailException('Couldn\'t reach Gmail. Check your connection and try again.');
    }
    if (res.statusCode == 403) {
      throw const GmailException('Gmail said no. Reconnect your account and allow Hisplit to send email.');
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw GmailException('Gmail couldn\'t send it (error ${res.statusCode}). Try again, or share it another way.');
    }
  }

  static String _explain(PlatformException e) {
    final s = '${e.code} ${e.message}';
    if (s.contains('network')) return 'No connection to Google. Check your internet and try again.';
    // ApiException 10: this build's signing key isn't registered for Google sign-in.
    if (s.contains(': 10') || s.contains('DEVELOPER_ERROR')) {
      return 'Gmail sign-in isn\'t set up for this build yet. Share the reminder another way for now.';
    }
    return _genericSignIn;
  }

  static const _genericSignIn = 'Google didn\'t connect that account. While Hisplit is in testing, only approved test accounts '
      'can send. Try another account, or share the reminder another way.';
}
