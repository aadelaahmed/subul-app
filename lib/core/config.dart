import 'package:flutter/foundation.dart';

/// Where the backend lives.
///
/// Override at build time: `flutter run --dart-define=API_BASE_URL=https://api.subul.app`.
/// Without it, debug builds talk to a backend on this computer: the Android emulator reaches the host
/// machine at 10.0.2.2; iOS simulator, desktop and web use 127.0.0.1 (not 'localhost', which may try
/// IPv6 first while the local backend listens on IPv4 only).
class AppConfig {
  static const String _fromDefine = String.fromEnvironment('API_BASE_URL');

  static Uri get apiBaseUrl {
    if (_fromDefine.isNotEmpty) return Uri.parse(_fromDefine);
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    return Uri.parse(isAndroid ? 'http://10.0.2.2:8080' : 'http://127.0.0.1:8080');
  }

  /// Shows the dev-login button. Only works against a backend running the `dev` profile.
  static const bool devLogin = bool.fromEnvironment('DEV_LOGIN', defaultValue: kDebugMode);
}
