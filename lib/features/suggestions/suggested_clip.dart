// Plain Dart (no Flutter): the scenarios run this same code against a live backend (`dart run tool/scenarios.dart`).
import '../../api/subul_api.dart';
import '../../core/api_exception.dart';
import '../../models/models.dart';

/// Where the clip of an accepted suggestion sits in its bab: what the clip page needs to open as if from the bab
/// (Adel, 8 Dec, NEXT-TASKS N9: "Inside its bab").
class ClipInBab {
  ClipInBab({required this.bab, required this.clips, required this.index, this.nextCursor});

  final Bab bab;

  /// The bab's clips read so far, in the admin's order, the found one among them. The clip page's list: «المقطع
  /// التالي» walks it, and reads the next page into it when it runs out.
  final List<Clip> clips;

  /// The found clip's place in [clips].
  final int index;

  /// The page after the last one read; null when the whole bab was read.
  String? nextCursor;
}

/// Finds clip [clipId] in the published bab [babId], reading the bab's clips 100 at a time (at most 20 pages).
///
/// Null when the bab is not published (any more), or the clip is not in it: the admin put it in another bab, or hid
/// it. The caller then opens the clip on its own (`GET /api/v1/clips/{id}`), which answers 404 when it is gone.
Future<ClipInBab?> findClipInBab(SubulApi api, int babId, int clipId) async {
  final bab = (await api.babs()).where((b) => b.id == babId).firstOrNull;
  if (bab == null) return null;
  final clips = <Clip>[];
  String? cursor;
  try {
    for (var pages = 0; pages < 20; pages++) {
      final page = await api.babClips(bab.slug, cursor: cursor, limit: 100);
      clips.addAll(page.items);
      cursor = page.nextCursor;
      final index = clips.indexWhere((c) => c.id == clipId);
      if (index >= 0) return ClipInBab(bab: page.bab, clips: clips, index: index, nextCursor: cursor);
      if (cursor == null) break;
    }
  } on ApiException catch (e) {
    if (e.isNotFound) return null; // the bab was hidden between the two calls
    rethrow;
  }
  return null;
}
