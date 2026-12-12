import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../core/session.dart' show TokenStore;
import 'notifier.dart';

/// The Firebase project the app listens to (NEXT-TASKS N18). Not secret: these values are in every app built with them.
/// Set at build time: `--dart-define-from-file=push.json` for a debug build, and in release.json for a release one.
/// Missing: push is off and the app still shows broadcasts on its home screen.
abstract final class PushConfig {
  static const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const androidAppId = String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
  static const iosAppId = String.fromEnvironment('FIREBASE_IOS_APP_ID');

  /// Every phone listens to one topic: the server keeps no device list. Debug builds listen to "all-dev", the topic of
  /// the server's dev profile, so a test broadcast never reaches real users.
  static const topic = String.fromEnvironment('PUSH_TOPIC', defaultValue: kDebugMode ? 'all-dev' : 'all');

  static String get appId => defaultTargetPlatform == TargetPlatform.iOS ? iosAppId : androidAppId;

  /// What the server stores with the phone's token (N19).
  static String get platform => defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';

  static bool get present => apiKey.isNotEmpty && projectId.isNotEmpty && senderId.isNotEmpty && appId.isNotEmpty;
}

/// What a broadcast's tap opens: `broadcast` (the app) or `broadcast:<clipId>` (that clip). The same string travels
/// through the reminders' tap path, so the home screen opens both.
abstract final class BroadcastPayload {
  static const prefix = 'broadcast';

  static String of(int? clipId) => clipId == null ? prefix : '$prefix:$clipId';

  static bool isBroadcast(String payload) => payload == prefix || payload.startsWith('$prefix:');

  static int? clipIdOf(String payload) =>
      payload.startsWith('$prefix:') ? int.tryParse(payload.substring(prefix.length + 1)) : null;

  /// From the message's data, as the server sends it (`clipId`, a string).
  static String fromData(Map<String, dynamic> data) => of(int.tryParse('${data['clipId'] ?? ''}'));
}

/// What a personal notification's tap opens (N19): `accepted:<clipId>` (the clip of the user's accepted suggestion) or
/// `review:<submissionId>` (the admin's review page of a new suggestion).
abstract final class AccountPayload {
  static String acceptedOf(int clipId) => 'accepted:$clipId';

  static String reviewOf(int submissionId) => 'review:$submissionId';

  static int? acceptedClip(String payload) =>
      payload.startsWith('accepted:') ? int.tryParse(payload.substring('accepted:'.length)) : null;

  static int? reviewSubmission(String payload) =>
      payload.startsWith('review:') ? int.tryParse(payload.substring('review:'.length)) : null;
}

/// The tap payload and the notification channel of a Firebase message, from its data (`type`: broadcast, accepted or
/// review).
({String payload, String channel}) pushTarget(Map<String, dynamic> data) {
  int? number(String key) => int.tryParse('${data[key] ?? ''}');
  final clipId = number('clipId');
  final submissionId = number('submissionId');
  return switch (data['type']) {
    'accepted' when clipId != null => (payload: AccountPayload.acceptedOf(clipId), channel: 'account'),
    'review' when submissionId != null => (payload: AccountPayload.reviewOf(submissionId), channel: 'account'),
    _ => (payload: BroadcastPayload.fromData(data), channel: 'broadcast'),
  };
}

/// The phone's side of push. The real one is [FirebasePush]; tests use a fake.
abstract class PushChannel {
  bool get supported;

  /// [onTap]: a notification was tapped (the app in the background, or started by it). [onForeground]: a message
  /// arrived while the app is open; Android shows nothing by itself then, so the app shows it on [channel].
  /// [onToken]: Firebase gave the phone a new token (personal notifications register it again).
  Future<void> init({
    required void Function(String payload) onTap,
    required void Function(String title, String body, String payload, String channel) onForeground,
    void Function(String token)? onToken,
  });

  Future<void> subscribe(String topic);

  Future<void> unsubscribe(String topic);

  /// This phone's Firebase token, for personal notifications (N19); null when there is none yet.
  Future<String?> token();
}

class NoPush implements PushChannel {
  const NoPush();

  @override
  bool get supported => false;

  @override
  Future<void> init({
    required void Function(String payload) onTap,
    required void Function(String title, String body, String payload, String channel) onForeground,
    void Function(String token)? onToken,
  }) async {}

  @override
  Future<void> subscribe(String topic) async {}

  @override
  Future<void> unsubscribe(String topic) async {}

  @override
  Future<String?> token() async => null;
}

/// Firebase Cloud Messaging on Android and iOS, set up from [PushConfig] (no google-services files are needed).
class FirebasePush implements PushChannel {
  @override
  bool get supported =>
      PushConfig.present &&
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<void> init({
    required void Function(String payload) onTap,
    required void Function(String title, String body, String payload, String channel) onForeground,
    void Function(String token)? onToken,
  }) async {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: PushConfig.apiKey,
          appId: PushConfig.appId,
          messagingSenderId: PushConfig.senderId,
          projectId: PushConfig.projectId,
          iosBundleId: 'app.subul.subul',
        ),
      );
    }
    final messaging = FirebaseMessaging.instance;
    // iOS shows a message that arrives while the app is open; Android does not, so the app shows it (below).
    await messaging.setForegroundNotificationPresentationOptions(alert: true, sound: true);
    FirebaseMessaging.onMessage.listen((m) {
      final n = m.notification;
      if (n == null || defaultTargetPlatform != TargetPlatform.android) return;
      final target = pushTarget(m.data);
      onForeground(n.title ?? 'سُبُل', n.body ?? '', target.payload, target.channel);
    });
    FirebaseMessaging.onMessageOpenedApp.listen((m) => onTap(pushTarget(m.data).payload));
    // The FCM registration token, which the server sends to with HTTP v1 "token". firebase_messaging 17 deprecates it for
    // register() / onRegistered (an installation id); switch when the server sends to those too (NEXT-TASKS N19).
    // ignore: deprecated_member_use
    if (onToken != null) messaging.onTokenRefresh.listen(onToken);
    final first = await messaging.getInitialMessage();
    if (first != null) onTap(pushTarget(first.data).payload);
  }

  @override
  Future<void> subscribe(String topic) async {
    await _apnsReady();
    await FirebaseMessaging.instance.subscribeToTopic(topic);
  }

  @override
  Future<void> unsubscribe(String topic) async {
    await _apnsReady();
    await FirebaseMessaging.instance.unsubscribeFromTopic(topic);
  }

  @override
  Future<String?> token() async {
    await _apnsReady();
    // ignore: deprecated_member_use
    return FirebaseMessaging.instance.getToken();
  }

  /// On iOS a topic can only be joined once Apple gave the phone its push token, which takes a moment after launch.
  static Future<void> _apnsReady() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    for (var i = 0; i < 10; i++) {
      if (await FirebaseMessaging.instance.getAPNSToken() != null) return;
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }
}

/// Push on this phone, both kinds:
/// * the admin's broadcasts (NEXT-TASKS N18): on by default; «تنبيهات مهمة من سُبُل» in التذكيرات turns them off (the phone
///   leaves the topic). When push can't start, the home screen still shows the newest one.
/// * personal notifications (N19): «تنبيهات حسابي», on by default for a signed-in user: the phone's token is registered
///   with the account (a suggestion accepted; for admins, each new suggestion), and removed when the switch goes off or
///   before signing out.
class Broadcasts extends ChangeNotifier {
  Broadcasts({
    required PushChannel push,
    required Notifier notifier,
    required TokenStore store,
    required void Function(String payload) onTap,
    Future<void> Function(String token, String platform)? register,
    Future<void> Function(String token)? unregister,
    bool Function()? signedIn,
  })  : _push = push,
        _notifier = notifier,
        _store = store,
        _onTap = onTap,
        _register = register,
        _unregister = unregister,
        _signedIn = signedIn;

  final PushChannel _push;
  final Notifier _notifier;
  final TokenStore _store;
  final void Function(String payload) _onTap;
  final Future<void> Function(String token, String platform)? _register;
  final Future<void> Function(String token)? _unregister;
  final bool Function()? _signedIn;

  static const _kOff = 'broadcasts.off';
  static const _kAccountOff = 'account-push.off';

  /// Ids of the notifications shown while the app was open: far from the reminders' (1-14).
  static const _foregroundIds = 9000;
  int _shown = 0;

  bool _on = true;
  bool _accountOn = true;
  bool _ready = false;
  bool _started = false;

  /// The token registered with the signed-in account, so it can be removed before signing out.
  String? _registered;

  bool get supported => _push.supported;

  /// The user wants broadcasts (the default).
  bool get on => _on;

  /// The user wants their personal notifications (the default, N19).
  bool get accountOn => _accountOn;

  /// Firebase started and the phone joined (or left) the topic as [on] says.
  bool get ready => _ready;

  /// This phone's token is registered with the signed-in account.
  bool get registered => _registered != null;

  Future<void> start() async {
    if (!_push.supported) return;
    _on = await _store.read(_kOff) != 'true';
    _accountOn = await _store.read(_kAccountOff) != 'true';
    notifyListeners();
    try {
      await _push.init(
        onTap: _onTap,
        onForeground: (title, body, payload, channel) => _notifier.show(
          id: _foregroundIds + (_shown++ % 50),
          channel: channel,
          title: title,
          body: body,
          payload: payload,
        ),
        onToken: (_) => syncAccount(),
      );
      _started = true;
      await (_on ? _push.subscribe(PushConfig.topic) : _push.unsubscribe(PushConfig.topic));
      _ready = true;
    } catch (_) {
      _ready = false; // no Google services on this phone, offline at first launch, …: the home screen still shows it
    }
    notifyListeners();
    await syncAccount();
  }

  /// Registers this phone with the signed-in account when the user wants personal notifications (after signing in,
  /// at start, when Firebase renews the token). Never throws: personal notifications are a bonus.
  Future<void> syncAccount() async {
    if (!_started || _register == null || !(_signedIn?.call() ?? false) || !_accountOn) return;
    try {
      final token = await _push.token();
      if (token == null) return;
      await _register(token, PushConfig.platform);
      _registered = token;
    } catch (_) {
      // Offline or the server is asleep: the next start or sign-in tries again.
    }
    notifyListeners();
  }

  /// Call while still signed in: this phone stops getting the account's notifications.
  Future<void> beforeSignOut() async {
    final token = _registered;
    _registered = null;
    if (token == null || _unregister == null) return;
    try {
      await _unregister(token);
    } catch (_) {
      // Offline: the server forgets the token when Firebase says it is gone, or the next account takes it over.
    }
  }

  Future<void> setAccountOn(bool on) async {
    _accountOn = on;
    notifyListeners();
    if (on) {
      await _store.delete(_kAccountOff);
      await syncAccount();
    } else {
      await _store.write(_kAccountOff, 'true');
      await beforeSignOut();
      notifyListeners();
    }
  }

  static const _kHidden = 'broadcasts.hidden';

  /// The home screen's announcement the user hid («إخفاء»); the next broadcast shows again.
  Future<int?> hiddenId() async => int.tryParse(await _store.read(_kHidden) ?? '');

  Future<void> hide(int id) => _store.write(_kHidden, '$id');

  Future<void> setOn(bool on) async {
    _on = on;
    notifyListeners();
    if (on) {
      await _store.delete(_kOff);
    } else {
      await _store.write(_kOff, 'true');
    }
    if (!_push.supported) return;
    try {
      await (on ? _push.subscribe(PushConfig.topic) : _push.unsubscribe(PushConfig.topic));
      _ready = true;
    } catch (_) {
      _ready = false;
    }
    notifyListeners();
  }
}
