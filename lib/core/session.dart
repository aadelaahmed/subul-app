import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/models.dart';

/// Where the access token is kept between app launches.
abstract class TokenStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Keychain on iOS, Keystore-backed storage on Android.
class SecureTokenStore implements TokenStore {
  const SecureTokenStore([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) => _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Keeps values in memory only: for tests.
class MemoryTokenStore implements TokenStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// Who is signed in. Keeps the access token (it lasts 14 days) so the user stays signed in,
/// and tells listeners when that changes.
class Session extends ChangeNotifier {
  Session({TokenStore? store}) : _store = store ?? const SecureTokenStore();

  static const _tokenKey = 'subul.accessToken';
  static const _expiresKey = 'subul.expiresAt';

  final TokenStore _store;

  String? _token;
  DateTime? _expiresAt;
  Me? _user;

  /// The token to send, or null when signed out or expired.
  String? get token {
    final expires = _expiresAt;
    if (_token == null || expires == null || DateTime.now().isAfter(expires)) return null;
    return _token;
  }

  bool get isSignedIn => token != null;

  /// Filled after sign-in, or after [refreshUser] on app start.
  Me? get user => _user;

  bool get isAdmin => _user?.isAdmin ?? false;

  /// Reads a saved token. Call once at startup, before the first API call.
  Future<void> load() async {
    _token = await _store.read(_tokenKey);
    final expires = await _store.read(_expiresKey);
    _expiresAt = expires == null ? null : DateTime.tryParse(expires);
    if (token == null) await _clear();
    notifyListeners();
  }

  Future<void> signedIn(LoginResponse login) async {
    _token = login.accessToken;
    _expiresAt = login.expiresAt;
    _user = login.user;
    await _store.write(_tokenKey, login.accessToken);
    await _store.write(_expiresKey, login.expiresAt.toIso8601String());
    notifyListeners();
  }

  /// Sets the user after GET /me (the token alone does not carry the name).
  void refreshUser(Me me) {
    _user = me;
    notifyListeners();
  }

  Future<void> signOut() async {
    await _clear();
    notifyListeners();
  }

  Future<void> _clear() async {
    _token = null;
    _expiresAt = null;
    _user = null;
    await _store.delete(_tokenKey);
    await _store.delete(_expiresKey);
  }
}
