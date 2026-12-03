import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Gets a Google ID token for our backend (POST /api/v1/auth/google verifies it).
abstract class GoogleIdTokens {
  /// False until the OAuth client ids are configured for this build (see [GoogleSignInTokens]).
  bool get available;

  /// Shows Google's account picker. Null when the user cancels.
  Future<String?> signIn();

  Future<void> signOut();
}

/// The real one, from package:google_sign_in.
///
/// Configured at build time, so no ids live in the code:
/// `flutter run --dart-define=GOOGLE_SERVER_CLIENT_ID=<web client id> --dart-define=GOOGLE_IOS_CLIENT_ID=<ios client id>`.
/// The server client id is the Web OAuth client: Google issues the ID token for it, so it must also be in
/// the backend's SUBUL_GOOGLE_CLIENT_IDS. Android needs no client id here (package name + SHA-1 are
/// registered in Google Cloud instead); iOS needs its own client id and the reversed id as a URL scheme.
class GoogleSignInTokens implements GoogleIdTokens {
  static const _serverClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');
  static const _iosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');

  Future<void>? _initialized;

  @override
  bool get available {
    if (kIsWeb || _serverClientId.isEmpty) return false;
    if (defaultTargetPlatform == TargetPlatform.iOS && _iosClientId.isEmpty) return false;
    return defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;
  }

  Future<void> _init() => _initialized ??= GoogleSignIn.instance.initialize(
        clientId: defaultTargetPlatform == TargetPlatform.iOS ? _iosClientId : null,
        serverClientId: _serverClientId,
      );

  @override
  Future<String?> signIn() async {
    await _init();
    try {
      final account = await GoogleSignIn.instance.authenticate();
      return account.authentication.idToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  @override
  Future<void> signOut() async {
    if (!available) return;
    await _init();
    await GoogleSignIn.instance.signOut();
  }
}
