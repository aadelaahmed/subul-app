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

/// The phone's side of push. The real one is [FirebasePush]; tests use a fake.
abstract class PushChannel {
  bool get supported;

  /// [onTap]: a notification was tapped (the app in the background, or started by it). [onForeground]: a broadcast
  /// arrived while the app is open; Android shows nothing by itself then, so the app shows it.
  Future<void> init({
    required void Function(String payload) onTap,
    required void Function(String title, String body, String payload) onForeground,
  });

  Future<void> subscribe(String topic);

  Future<void> unsubscribe(String topic);
}

class NoPush implements PushChannel {
  const NoPush();

  @override
  bool get supported => false;

  @override
  Future<void> init({
    required void Function(String payload) onTap,
    required void Function(String title, String body, String payload) onForeground,
  }) async {}

  @override
  Future<void> subscribe(String topic) async {}

  @override
  Future<void> unsubscribe(String topic) async {}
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
    required void Function(String title, String body, String payload) onForeground,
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
    // iOS shows a broadcast that arrives while the app is open; Android does not, so the app shows it (below).
    await messaging.setForegroundNotificationPresentationOptions(alert: true, sound: true);
    FirebaseMessaging.onMessage.listen((m) {
      final n = m.notification;
      if (n == null || defaultTargetPlatform != TargetPlatform.android) return;
      onForeground(n.title ?? 'سُبُل', n.body ?? '', BroadcastPayload.fromData(m.data));
    });
    FirebaseMessaging.onMessageOpenedApp.listen((m) => onTap(BroadcastPayload.fromData(m.data)));
    final first = await messaging.getInitialMessage();
    if (first != null) onTap(BroadcastPayload.fromData(first.data));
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

  /// On iOS a topic can only be joined once Apple gave the phone its push token, which takes a moment after launch.
  static Future<void> _apnsReady() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    for (var i = 0; i < 10; i++) {
      if (await FirebaseMessaging.instance.getAPNSToken() != null) return;
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }
}

/// The admin's broadcasts on this phone (NEXT-TASKS N18): on by default; «تنبيهات مهمة من سُبُل» in التذكيرات turns them
/// off (the phone leaves the topic). Push is a bonus: when it can't start, the home screen still shows the newest one.
class Broadcasts extends ChangeNotifier {
  Broadcasts({
    required PushChannel push,
    required Notifier notifier,
    required TokenStore store,
    required void Function(String payload) onTap,
  })  : _push = push,
        _notifier = notifier,
        _store = store,
        _onTap = onTap;

  final PushChannel _push;
  final Notifier _notifier;
  final TokenStore _store;
  final void Function(String payload) _onTap;

  static const _kOff = 'broadcasts.off';

  /// Ids of the notifications shown while the app was open: far from the reminders' (1-14).
  static const _foregroundIds = 9000;
  int _shown = 0;

  bool _on = true;
  bool _ready = false;

  bool get supported => _push.supported;

  /// The user wants them (the default).
  bool get on => _on;

  /// Firebase started and the phone joined (or left) the topic as [on] says.
  bool get ready => _ready;

  Future<void> start() async {
    if (!_push.supported) return;
    _on = await _store.read(_kOff) != 'true';
    notifyListeners();
    try {
      await _push.init(
        onTap: _onTap,
        onForeground: (title, body, payload) => _notifier.show(
          id: _foregroundIds + (_shown++ % 50),
          channel: 'broadcast',
          title: title,
          body: body,
          payload: payload,
        ),
      );
      await (_on ? _push.subscribe(PushConfig.topic) : _push.unsubscribe(PushConfig.topic));
      _ready = true;
    } catch (_) {
      _ready = false; // no Google services on this phone, offline at first launch, …: the home screen still shows it
    }
    notifyListeners();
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
