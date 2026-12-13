import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import 'google_web_button.dart';

/// Gets a Google ID token for our backend (POST /api/v1/auth/google verifies it).
abstract class GoogleIdTokens {
  /// False until the OAuth client ids are configured for this build (see [GoogleSignInTokens]).
  bool get available;

  /// Shows Google's account picker. Null when the user cancels. Not on the web: see [webButton].
  Future<String?> signIn();

  /// On the web (N25), Google draws its own button and a click on it signs in: the ID token then arrives on
  /// [webIdTokens]. Null where the app opens the account picker itself ([signIn]).
  Widget? webButton();

  /// ID tokens from [webButton]'s sign-ins. Empty off the web.
  Stream<String> get webIdTokens;

  Future<void> signOut();
}

/// The real one, from package:google_sign_in.
///
/// Configured at build time, so no ids live in the code:
/// `flutter run --dart-define=GOOGLE_SERVER_CLIENT_ID=<web client id> --dart-define=GOOGLE_IOS_CLIENT_ID=<ios client id>`.
/// The server client id is the Web OAuth client: Google issues the ID token for it, so it must also be in
/// the backend's SUBUL_GOOGLE_CLIENT_IDS. Android needs no client id here (package name + SHA-1 are
/// registered in Google Cloud instead); iOS needs its own client id and the reversed id as a URL scheme.
/// The web app (N25) signs in with that same Web client, whose "Authorized JavaScript origins" in Google Cloud
/// must list the address the app is served from (e.g. `https://<server>`).
class GoogleSignInTokens implements GoogleIdTokens {
  static const _serverClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');
  static const _iosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');

  Future<void>? _initialized;

  @override
  bool get available {
    if (_serverClientId.isEmpty) return false;
    if (kIsWeb) return true;
    if (defaultTargetPlatform == TargetPlatform.iOS && _iosClientId.isEmpty) return false;
    return defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;
  }

  Future<void> _init() => _initialized ??= kIsWeb
      // On the web the Web client signs in directly (no server client id there).
      ? GoogleSignIn.instance.initialize(clientId: _serverClientId)
      : GoogleSignIn.instance.initialize(
          clientId: defaultTargetPlatform == TargetPlatform.iOS ? _iosClientId : null,
          serverClientId: _serverClientId,
        );

  @override
  Widget? webButton() {
    if (!kIsWeb || !available) return null;
    // Google's button can only be drawn once the plugin is set up.
    return FutureBuilder<void>(
      future: _init(),
      builder: (context, done) => done.connectionState == ConnectionState.done
          ? googleWebButton()
          : const SizedBox(height: 44),
    );
  }

  @override
  Stream<String> get webIdTokens {
    if (!kIsWeb || !available) return const Stream.empty();
    return Stream.fromFuture(_init()).asyncExpand((_) => GoogleSignIn.instance.authenticationEvents
        .where((e) => e is GoogleSignInAuthenticationEventSignIn)
        .map((e) => (e as GoogleSignInAuthenticationEventSignIn).user.authentication.idToken)
        .where((t) => t != null)
        .cast<String>());
  }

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
