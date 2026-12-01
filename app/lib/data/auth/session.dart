import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

import '../api/auth_api.dart';

/// Where tokens live. Secure storage on a phone; memory in tests.
abstract class TokenStore {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

class SecureTokenStore implements TokenStore {
  static const _s = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _s.read(key: key);

  @override
  Future<void> write(String key, String? value) => value == null ? _s.delete(key: key) : _s.write(key: key, value: value);
}

class MemoryTokenStore implements TokenStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String? value) async => value == null ? values.remove(key) : values[key] = value;
}

/// Who is signed in on this device (docs/01 §8.4). Signing in needs the
/// internet once; after that, everything a child does works offline and never
/// looks at the tokens.
class Session extends ChangeNotifier {
  Session(this._api, this._store);

  final AuthApi _api;
  final TokenStore _store;

  static const _kAccess = 'access_token';
  static const _kRefresh = 'refresh_token';
  static const _kParent = 'parent_id';
  static const _kEmail = 'parent_email';
  static const _kDevice = 'device_id';

  String? _parentId;
  String? _email;
  late String deviceId;

  /// Kept in memory only, between registering and confirming the email,
  /// so the parent isn't asked for the password twice.
  ({String email, String password})? _pending;

  bool get signedIn => _parentId != null;
  String? get email => _email;
  String? get pendingEmail => _pending?.email;

  Future<void> load() async {
    _parentId = await _store.read(_kParent);
    _email = await _store.read(_kEmail);
    deviceId = await _store.read(_kDevice) ?? const Uuid().v4();
    await _store.write(_kDevice, deviceId);
  }

  Future<void> register(String email, String password) async {
    await _api.register(email: email, password: password);
    _pending = (email: email, password: password);
    notifyListeners();
  }

  /// Confirms the email and, right after registering, signs straight in.
  /// Returns false if the parent must now log in themselves.
  Future<bool> verify(String email, String code) async {
    await _api.verifyEmail(email: email, code: code);
    final p = _pending;
    if (p != null && p.email == email) {
      await login(p.email, p.password);
      return true;
    }
    return false;
  }

  Future<void> resend(String email) => _api.resendCode(email: email);

  Future<void> login(String email, String password) async {
    final t = await _api.login(email: email, password: password, deviceId: deviceId);
    await _store.write(_kAccess, t.access);
    await _store.write(_kRefresh, t.refresh);
    await _store.write(_kParent, t.parentId);
    await _store.write(_kEmail, t.email);
    _parentId = t.parentId;
    _email = t.email;
    _pending = null;
    notifyListeners();
  }

  /// Revokes the refresh token if online; signs out locally either way.
  Future<void> logout() async {
    final access = await _store.read(_kAccess);
    final refresh = await _store.read(_kRefresh);
    if (access != null && refresh != null) {
      try {
        await _api.logout(accessToken: access, refreshToken: refresh);
      } on ApiException catch (e) {
        debugPrint('logout offline or failed: ${e.code}');
      }
    }
    for (final k in [_kAccess, _kRefresh, _kParent, _kEmail]) {
      await _store.write(k, null);
    }
    _parentId = null;
    _email = null;
    notifyListeners();
  }
}

/// Overridden in main() with a loaded Session.
final sessionProvider = Provider<Session>((ref) => throw UnimplementedError('sessionProvider must be overridden'));
