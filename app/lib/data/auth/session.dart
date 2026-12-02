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
  static const _kTestMode = 'test_mode';

  String? _parentId;
  String? _email;
  late String deviceId;

  /// Kept in memory only, between registering and confirming the email,
  /// so the parent isn't asked for the password twice.
  ({String email, String password})? _pending;

  /// The refresh token stopped working (expired or revoked): sync pauses and
  /// the grown-ups area asks to log in again. Play is unaffected (design §8.4).
  bool needsLogin = false;

  bool get signedIn => _parentId != null;

  /// "Try without an account": play and profiles work as usual, but only on
  /// this phone (nothing is backed up). Signing up or logging in later ends it,
  /// and everything made in test mode is then backed up to that account.
  bool get testMode => _testMode && !signedIn;
  bool _testMode = false;

  /// Can use the app (child mode and grown-ups area).
  bool get canPlay => signedIn || testMode;
  String? get email => _email;
  String? get pendingEmail => _pending?.email;

  Future<void> load() async {
    _parentId = await _store.read(_kParent);
    _email = await _store.read(_kEmail);
    _testMode = await _store.read(_kTestMode) == '1';
    deviceId = await _store.read(_kDevice) ?? const Uuid().v4();
    await _store.write(_kDevice, deviceId);
  }

  Future<void> startTestMode() async {
    await _store.write(_kTestMode, '1');
    _testMode = true;
    notifyListeners();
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
    await _saveTokens(t);
    await _store.write(_kParent, t.parentId);
    await _store.write(_kEmail, t.email);
    await _store.write(_kTestMode, null);
    _testMode = false;
    _parentId = t.parentId;
    _email = t.email;
    _pending = null;
    needsLogin = false;
    notifyListeners();
  }

  Future<void> _saveTokens(Tokens t) async {
    await _store.write(_kAccess, t.access);
    await _store.write(_kRefresh, t.refresh);
  }

  /// Runs an API call with the access token. If it has expired (15 min), swaps
  /// the refresh token for new ones and tries once more. If that fails too,
  /// sets [needsLogin] and throws `needs_login`.
  Future<T> authorized<T>(Future<T> Function(String accessToken) call) async {
    if (needsLogin) throw const ApiException('needs_login');
    final access = await _store.read(_kAccess);
    if (access != null) {
      try {
        return await call(access);
      } on ApiException catch (e) {
        if (!e.unauthorized) rethrow;
      }
    }
    final refresh = await _store.read(_kRefresh);
    if (refresh == null) return _loginNeeded();
    try {
      final t = await _api.refresh(refreshToken: refresh);
      await _saveTokens(t);
      return await call(t.access);
    } on ApiException catch (e) {
      if (e.unauthorized) return _loginNeeded();
      rethrow;
    }
  }

  Never _loginNeeded() {
    needsLogin = true;
    notifyListeners();
    throw const ApiException('needs_login');
  }

  /// Forget everything on this device without calling the server (the account is already gone).
  Future<void> clearLocal() async {
    for (final k in [_kAccess, _kRefresh, _kParent, _kEmail, _kTestMode]) {
      await _store.write(k, null);
    }
    _testMode = false;
    _parentId = null;
    _email = null;
    needsLogin = false;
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
    await clearLocal();
  }
}

/// Overridden in main() with a loaded Session.
final sessionProvider = Provider<Session>((ref) => throw UnimplementedError('sessionProvider must be overridden'));
