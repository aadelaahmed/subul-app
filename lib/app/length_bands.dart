import 'package:flutter/foundation.dart';

import '../api/subul_api.dart';
import '../models/models.dart';

/// The minutes shown under قصير / متوسط / طويل. Starts at the server's defaults and is replaced by
/// what the server says once [refreshLengthBands] has answered, so a change on the server needs no
/// app release.
final ValueNotifier<LengthBands> lengthBands = ValueNotifier(LengthBands.defaults);

/// Asks the server once; offline or on an error the current values stay.
Future<void> refreshLengthBands(SubulApi api) async {
  try {
    lengthBands.value = await api.lengthBands();
  } catch (_) {
    // Keep what we have: the hints are only help text.
  }
}
