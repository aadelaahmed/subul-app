import 'package:flutter/widgets.dart';

import '../api/admin_api.dart';
import '../api/subul_api.dart';
import '../core/google_auth.dart';
import '../core/session.dart';
import '../features/admin/pending_reviews.dart';
import '../notifications/reminders.dart';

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
      pendingReviews != oldWidget.pendingReviews;
}
