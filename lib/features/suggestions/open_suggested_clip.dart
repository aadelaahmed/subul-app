import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../common/messages.dart';
import '../../core/api_exception.dart';
import '../../models/models.dart';
import '../clip/clip_screen.dart';
import 'suggested_clip.dart';

/// Said when the clip an accepted suggestion became is gone: the admin hid or deleted it since.
const suggestedClipGone = 'لم يعد هذا المقطع متاحًا: ربما أخفاه المشرف أو حذفه.';

/// The clip page's top line for a clip opened outside its bab.
const suggestedClipCrumb = 'من اقتراحاتك';

/// Opens the clip [item] became (NEXT-TASKS N9). Inside its bab, as if opened there, so «المقطع التالي» goes on through
/// the bab; on its own when it is not in that bab any more; a message when it is gone.
Future<void> openSuggestedClip(BuildContext context, MySubmission item) async {
  final clipId = item.clipId;
  if (clipId == null) return;
  final api = AppScope.of(context).api;
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    // Its bab may have been deleted since (doc 39): then the clip opens on its own.
    final babId = item.babId;
    final found = babId == null ? null : await findClipInBab(api, babId, clipId);
    if (found != null) {
      navigator.push(MaterialPageRoute<void>(
        builder: (_) => ClipScreen(
          bab: found.bab,
          clips: found.clips,
          index: found.index,
          // «المقطع التالي» past what was read goes on into the bab's following pages.
          loadMore: found.nextCursor == null
              ? null
              : () async {
                  final at = found.nextCursor;
                  if (at == null) return;
                  final more = await api.babClips(found.bab.slug, cursor: at, limit: 100);
                  found.clips.addAll(more.items);
                  found.nextCursor = more.nextCursor;
                },
        ),
      ));
      return;
    }
    final clip = await api.clip(clipId);
    navigator.push(MaterialPageRoute<void>(
      builder: (_) => ClipScreen(
        bab: Bab(id: babId ?? 0, slug: '', name: item.babName, clipCount: 1),
        clips: [clip],
        index: 0,
        total: 1,
        crumb: suggestedClipCrumb,
      ),
    ));
  } on ApiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.isNotFound ? suggestedClipGone : errorMessage(e))));
  }
}
