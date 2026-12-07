import 'package:flutter/foundation.dart';

import '../api/subul_api.dart';
import '../models/models.dart';

/// Which sites go in the video field and which in the audio field. Starts at the server's defaults and is
/// replaced by what the server says once [refreshLinkSites] has answered, so a site added on the server needs no
/// app release.
final ValueNotifier<LinkSites> linkSites = ValueNotifier(LinkSites.defaults);

/// Asks the server once; offline or on an error the current lists stay.
Future<void> refreshLinkSites(SubulApi api) async {
  try {
    linkSites.value = await api.linkSites();
  } catch (_) {
    // Keep what we have: the lists only help people put a link in the right field; the server checks anyway.
  }
}
