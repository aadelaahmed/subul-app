import 'package:flutter/foundation.dart';

import '../../api/admin_api.dart';
import '../../core/session.dart';

/// How many suggestions wait for review, for the badge an admin sees on حسابي and on
/// "مراجعة الاقتراحات". No push notifications: the count is fetched when the app starts or comes back
/// to the front, when the account tab opens, and after reviewing.
class PendingReviews extends ChangeNotifier {
  PendingReviews({required AdminApi admin, required Session session})
      : _admin = admin,
        _session = session;

  final AdminApi _admin;
  final Session _session;

  int _count = 0;
  int get count => _count;

  Future<void> refresh() async {
    int next = 0;
    if (_session.isAdmin) {
      try {
        next = await _admin.pendingCount();
      } catch (_) {
        next = _count; // offline: keep showing what we knew
      }
    }
    if (next != _count) {
      _count = next;
      notifyListeners();
    }
  }
}
