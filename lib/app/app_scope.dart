import 'package:flutter/widgets.dart';

import '../api/admin_api.dart';
import '../api/subul_api.dart';
import '../core/google_auth.dart';
import '../core/session.dart';
import '../features/admin/pending_reviews.dart';
import '../notifications/push.dart';
import '../notifications/reminders.dart';
import 'appearance.dart';

/// Gives every screen the API clients and the session, without a state-management package.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.api,
    required this.admin,
    required this.session,
    required this.google,
    this.reminders,
    this.pendingReviews,
    this.appearance,
    this.broadcasts,
    required super.child,
  });

  final SubulApi api;
  final AdminApi admin;
  final Session session;
  final GoogleIdTokens google;

  /// The phone reminders; null where they don't exist (most widget tests).
  final Reminders? reminders;

  /// The admin's "waiting for review" count; null in tests that don't need it.
  final PendingReviews? pendingReviews;

  /// Light, dark or the phone's setting; null in tests that don't need it (no theme button then).
  final Appearance? appearance;

  /// The admin's broadcasts on this phone (push and the user's choice, N18); null where there is no push (tests).
  final Broadcasts? broadcasts;

  /// The scope, or null where there is none (a widget shown on its own in a test).
  static AppScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>();

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'No AppScope above this widget');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      api != oldWidget.api ||
      admin != oldWidget.admin ||
      session != oldWidget.session ||
      google != oldWidget.google ||
      reminders != oldWidget.reminders ||
      pendingReviews != oldWidget.pendingReviews ||
      appearance != oldWidget.appearance ||
      broadcasts != oldWidget.broadcasts;
}
