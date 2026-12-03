import 'package:flutter/widgets.dart';

import '../api/admin_api.dart';
import '../api/subul_api.dart';
import '../core/google_auth.dart';
import '../core/session.dart';

/// Gives every screen the API clients and the session, without a state-management package.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.api,
    required this.admin,
    required this.session,
    required this.google,
    required super.child,
  });

  final SubulApi api;
  final AdminApi admin;
  final Session session;
  final GoogleIdTokens google;

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'No AppScope above this widget');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      api != oldWidget.api || admin != oldWidget.admin || session != oldWidget.session || google != oldWidget.google;
}
