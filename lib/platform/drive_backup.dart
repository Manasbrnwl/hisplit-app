import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

/// Hisplit's hidden app folder in the user's own Drive. Hisplit can't see
/// anything else in their Drive, and the folder doesn't show in Drive's file list.
const driveAppDataScope = 'https://www.googleapis.com/auth/drive.appdata';
const backupFileName = 'hisplit-backup.sqlite';

class DriveException implements Exception {
  const DriveException(this.message);
  final String message;
  @override
  String toString() => message;
}

@immutable
class DriveBackupInfo {
  const DriveBackupInfo({required this.id, required this.modified, required this.bytes});
  final String id;
  final DateTime modified;
  final int bytes;
}

/// Uploads and fetches the single backup file over the Drive REST API, straight
/// from the phone. There is no Hisplit server in between.
class DriveBackup {
  DriveBackup(this._gsi);
  final GoogleSignIn _gsi;

  static const _api = 'https://www.googleapis.com/drive/v3/files';
  static const _upload = 'https://www.googleapis.com/upload/drive/v3/files';

  /// Signs in if needed and asks for the app-folder scope. Null if the user backs out.
  Future<GoogleSignInAccount?> connect({bool interactive = true}) async {
    try {
      var account = _gsi.currentUser ?? await _gsi.signInSilently();
      if (account == null && interactive) account = await _gsi.signIn();
      if (account == null) return null;
      if (!interactive) return account; // silent callers just try and handle a 403
      return await _gsi.requestScopes(const [driveAppDataScope]) ? account : null;
    } on PlatformException {
      throw const DriveException('Couldn\'t sign in to Google. Check your connection and try again.');
    }
  }

  Future<Map<String, String>> _headers(GoogleSignInAccount a) => a.authHeaders;

  Future<DriveBackupInfo?> latest(GoogleSignInAccount account) async {
    final uri = Uri.parse(_api).replace(queryParameters: {
      'spaces': 'appDataFolder',
      'q': "name = '$backupFileName' and trashed = false",
      'fields': 'files(id,modifiedTime,size)',
      'orderBy': 'modifiedTime desc',
      'pageSize': '1',
    });
    final res = await _send(() async => http.get(uri, headers: await _headers(account)), account);
    final files = (jsonDecode(res.body) as Map<String, dynamic>)['files'] as List<dynamic>;
    if (files.isEmpty) return null;
    final f = files.first as Map<String, dynamic>;
    return DriveBackupInfo(id: f['id'] as String, modified: DateTime.parse(f['modifiedTime'] as String).toLocal(), bytes: int.tryParse('${f['size']}') ?? 0);
  }

  /// Replaces the backup (one file, updated in place) and returns its new info.
  Future<DriveBackupInfo> upload(GoogleSignInAccount account, Uint8List bytes) async {
    final existing = await latest(account);
    late http.Response res;
    if (existing != null) {
      res = await _send(
        () async => http.patch(
          Uri.parse('$_upload/${existing.id}?uploadType=media&fields=id,modifiedTime,size'),
          headers: {...await _headers(account), 'Content-Type': 'application/octet-stream'},
          body: bytes,
        ),
        account,
      );
    } else {
      const boundary = 'hisplit-backup-boundary';
      final meta = jsonEncode({'name': backupFileName, 'parents': ['appDataFolder']});
      final body = BytesBuilder()
        ..add(utf8.encode('--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$meta\r\n'))
        ..add(utf8.encode('--$boundary\r\nContent-Type: application/octet-stream\r\n\r\n'))
        ..add(bytes)
        ..add(utf8.encode('\r\n--$boundary--\r\n'));
      res = await _send(
        () async => http.post(
          Uri.parse('$_upload?uploadType=multipart&fields=id,modifiedTime,size'),
          headers: {...await _headers(account), 'Content-Type': 'multipart/related; boundary=$boundary'},
          body: body.takeBytes(),
        ),
        account,
      );
    }
    final f = jsonDecode(res.body) as Map<String, dynamic>;
    return DriveBackupInfo(id: f['id'] as String, modified: DateTime.parse(f['modifiedTime'] as String).toLocal(), bytes: int.tryParse('${f['size']}') ?? bytes.length);
  }

  Future<void> delete(GoogleSignInAccount account, DriveBackupInfo info) async {
    await _send(() async => http.delete(Uri.parse('$_api/${info.id}'), headers: await _headers(account)), account);
  }

  Future<Uint8List> download(GoogleSignInAccount account, DriveBackupInfo info) async {
    final res = await _send(() async => http.get(Uri.parse('$_api/${info.id}?alt=media'), headers: await _headers(account)), account);
    return res.bodyBytes;
  }

  /// One retry after refreshing an expired token; readable errors otherwise.
  Future<http.Response> _send(Future<http.Response> Function() call, GoogleSignInAccount account) async {
    http.Response res;
    try {
      res = await call();
      if (res.statusCode == 401) {
        await account.clearAuthCache();
        res = await call();
      }
    } on PlatformException {
      throw const DriveException('Google sign-in expired. Connect your account again.');
    } catch (_) {
      throw const DriveException('Couldn\'t reach Google Drive. Check your connection and try again.');
    }
    if (res.statusCode == 403) {
      throw const DriveException('Drive said no. Reconnect and allow Hisplit to use its backup folder.');
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw DriveException('Google Drive returned an error (${res.statusCode}). Try again in a minute.');
    }
    return res;
  }
}
