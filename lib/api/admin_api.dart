import '../core/api_client.dart';
import '../models/models.dart';

/// Admin endpoints (/api/v1/admin/**). Every call needs a token with the ADMIN role; others get 403.
class AdminApi {
  AdminApi(this._client);

  final ApiClient _client;

  static const _base = '/api/v1/admin';

  // ---------------------------------------------------------------- Abwab

  Future<List<AdminBab>> babs() async => (await _client.get('$_base/babs') as List)
      .map((e) => AdminBab.fromJson(e as Map<String, dynamic>))
      .toList();

  Future<AdminBab> bab(int id) async => AdminBab.fromJson(await _client.get('$_base/babs/$id') as Map<String, dynamic>);

  /// Abwab and clips matching [q], hidden ones too (NEXT-TASKS N8): Arabic spelling differences are ignored, a pasted
  /// link finds its clip, digits alone find a clip by id. At most [limit] (1-50, default 20) of each kind.
  Future<AdminSearch> search(String q, {int? limit}) async =>
      AdminSearch.fromJson(await _client.get('$_base/search', query: {'q': q, 'limit': limit}) as Map<String, dynamic>);

  /// Clips that may be the same episode as a link titled [title] (doc 41): most of their words shared with the clip's
  /// title or its video's title; best first, at most [limit] (1-10, default 3).
  Future<List<AdminSearchHit>> similar(String title, {int? limit}) async =>
      [for (final h in (await _client.get('$_base/search/similar', query: {'title': title, 'limit': limit}) as List))
        AdminSearchHit.fromJson(h as Map<String, dynamic>)];

  /// Created unpublished unless [published] is true.
  Future<AdminBab> createBab({
    required String slug,
    required String name,
    String? description,
    int? sortOrder,
    bool? published,
  }) async =>
      AdminBab.fromJson(await _client.post('$_base/babs', {
        'slug': slug,
        'name': name,
        'description': description,
        'sortOrder': sortOrder,
        'published': published,
      }) as Map<String, dynamic>);

  /// Replaces every field.
  Future<AdminBab> updateBab(
    int id, {
    required String slug,
    required String name,
    String? description,
    required int sortOrder,
    required bool published,
  }) async =>
      AdminBab.fromJson(await _client.put('$_base/babs/$id', {
        'slug': slug,
        'name': name,
        'description': description,
        'sortOrder': sortOrder,
        'published': published,
      }) as Map<String, dynamic>);

  /// 409 if suggestions point to it: unpublish instead.
  Future<void> deleteBab(int id) => _client.delete('$_base/babs/$id');

  /// Deletes abwab, each with the clips only in it (doc 39). [dryRun]: deletes nothing, says what would go.
  Future<DeleteResult> deleteBabs(List<int> ids, {bool dryRun = false}) async => DeleteResult.fromJson(
      await _client.post('$_base/babs/delete', {'ids': ids, 'dryRun': dryRun}) as Map<String, dynamic>);

  /// Every clip in the bab, published or not, in order.
  Future<List<RankedClip>> babClips(int id) async => (await _client.get('$_base/babs/$id/clips') as List)
      .map((e) => RankedClip.fromJson(e as Map<String, dynamic>))
      .toList();

  /// Send every clip id in the bab, first to last.
  Future<List<RankedClip>> reorderBabClips(int id, List<int> clipIds) async =>
      (await _client.put('$_base/babs/$id/clips/order', {'clipIds': clipIds}) as List)
          .map((e) => RankedClip.fromJson(e as Map<String, dynamic>))
          .toList();

  // ---------------------------------------------------------------- Sources

  Future<Source> createSource({required String name, String? url, String? imageUrl, String? description}) async =>
      Source.fromJson(await _client.post('$_base/sources', {
        'name': name,
        'url': url,
        'imageUrl': imageUrl,
        'description': description,
      }) as Map<String, dynamic>);

  Future<Source> updateSource(int id,
          {required String name, String? url, String? imageUrl, String? description}) async =>
      Source.fromJson(await _client.put('$_base/sources/$id', {
        'name': name,
        'url': url,
        'imageUrl': imageUrl,
        'description': description,
      }) as Map<String, dynamic>);

  Future<void> deleteSource(int id) => _client.delete('$_base/sources/$id');

  // ---------------------------------------------------------------- Videos and clips

  /// Finds or creates the video for a link and fetches its YouTube details. [kind]: an audio link's errors come
  /// back on `audioUrl`.
  Future<ResolvedVideo> resolveVideo(String url, {int? sourceId, LinkKind kind = LinkKind.video}) async =>
      ResolvedVideo.fromJson(
        await _client.post('$_base/videos/resolve', {'url': url, 'sourceId': sourceId, 'kind': kind.name})
            as Map<String, dynamic>,
      );

  Future<AdminClip> clip(int id) async => AdminClip.fromJson(await _client.get('$_base/clips/$id') as Map<String, dynamic>);

  /// The video link is [url] (or [videoId], an existing video), the audio link [audioUrl]; at least one.
  /// Starts at 0 and is published unless told otherwise.
  /// [useVideoPicture]: false shows Subul's own picture instead of the link's; null keeps the default (on).
  /// [length]: null lets the server compute it from the times and the video's length; give it to pick by
  /// hand. A 400 on `length` means it can't be computed (no end time, and the site gives no length).
  Future<AdminClip> createClip({
    String? url,
    String? audioUrl,
    int? videoId,
    int? sourceId,
    int? startSec,
    int? endSec,
    required String title,
    String? summary,
    ClipLength? length,
    bool? published,
    bool? useVideoPicture,
    required List<int> babIds,
  }) async =>
      AdminClip.fromJson(await _client.post('$_base/clips', {
        'url': url,
        'audioUrl': audioUrl,
        'videoId': videoId,
        'sourceId': sourceId,
        'startSec': startSec,
        'endSec': endSec,
        'title': title,
        'summary': summary,
        'length': length?.name,
        'published': published,
        'useVideoPicture': useVideoPicture,
        'babIds': babIds,
      }) as Map<String, dynamic>);

  /// Replaces every field; [babIds] replaces the abwab the clip is in. A [length] different from the clip's
  /// is the admin's pick and stays from then on; null (or the same value) lets it follow the new times.
  /// The links, [url] (video) and [audioUrl]: null keeps the clip's link, '' removes it, a link replaces it; at
  /// least one must remain.
  Future<AdminClip> updateClip(
    int id, {
    String? url,
    String? audioUrl,
    required int startSec,
    int? endSec,
    required String title,
    String? summary,
    ClipLength? length,
    required bool published,
    bool? useVideoPicture,
    required List<int> babIds,
  }) async =>
      AdminClip.fromJson(await _client.put('$_base/clips/$id', {
        'url': url,
        'audioUrl': audioUrl,
        'startSec': startSec,
        'endSec': endSec,
        'title': title,
        'summary': summary,
        'length': length?.name,
        'published': published,
        'useVideoPicture': useVideoPicture,
        'babIds': babIds,
      }) as Map<String, dynamic>);

  /// The show/hide switch: only [published] changes; the clip keeps its abwab and its place in them.
  /// Gives a clip its own picture (doc 38): the file itself, [contentType] e.g. image/jpeg. The server keeps a small
  /// JPEG of it; the answer carries `ownPicture`. 400 on `picture` when it cannot read it.
  Future<AdminClip> setClipPicture(int id, List<int> bytes, String contentType) async => AdminClip.fromJson(
      await _client.putBytes('$_base/clips/$id/picture', bytes, contentType) as Map<String, dynamic>);

  /// Takes the clip's own picture away: it shows its link's picture (or Subul's) again.
  Future<void> removeClipPicture(int id) => _client.delete('$_base/clips/$id/picture');

  Future<AdminClip> setClipPublished(int id, bool published) async => AdminClip.fromJson(
      await _client.put('$_base/clips/$id/published', {'published': published}) as Map<String, dynamic>);

  /// The length switch: only the length changes.
  Future<AdminClip> setClipLength(int id, ClipLength length) async => AdminClip.fromJson(
      await _client.put('$_base/clips/$id/length', {'length': length.name}) as Map<String, dynamic>);

  /// 409 if it came from an accepted suggestion: unpublish instead.
  Future<void> deleteClip(int id) => _client.delete('$_base/clips/$id');

  /// Deletes several clips at once (all or none). Returns how many.
  /// Sends a notification to every user and shows it in the app for a week (N18). 429 past the daily limit.
  Future<AdminBroadcast> sendBroadcast({required String title, required String body, int? clipId}) async =>
      AdminBroadcast.fromJson(await _client.post('$_base/broadcasts', {'title': title, 'body': body, 'clipId': clipId})
          as Map<String, dynamic>);

  /// The broadcasts sent, newest first.
  Future<List<AdminBroadcast>> broadcasts() async => (await _client.get('$_base/broadcasts') as List)
      .map((e) => AdminBroadcast.fromJson(e as Map<String, dynamic>))
      .toList();

  Future<int> deleteClips(List<int> ids) async =>
      ((await _client.post('$_base/clips/delete', {'ids': ids}) as Map<String, dynamic>)['clips'] as num?)?.toInt() ?? 0;

  // ---------------------------------------------------------------- Suggestions review

  /// How many suggestions wait for review (the badge on حسابي).
  Future<int> pendingCount() async =>
      ((await _client.get('$_base/submissions/count') as Map<String, dynamic>)['pending'] as num?)?.toInt() ?? 0;

  /// Grouped by video, soonest to expire first. [status]: pending, accepted, rejected or expired.
  Future<List<ReviewGroup>> reviewQueue({String status = 'pending'}) async =>
      (await _client.get('$_base/submissions', query: {'status': status}) as List)
          .map((e) => ReviewGroup.fromJson(e as Map<String, dynamic>))
          .toList();

  /// Suggestions in one status, newest first, one row each, with their pictures (doc 39).
  Future<List<ReviewRow>> reviewList({String status = 'pending'}) async =>
      (await _client.get('$_base/submissions/list', query: {'status': status}) as List)
          .map((e) => ReviewRow.fromJson(e as Map<String, dynamic>))
          .toList();

  /// One suggestion opened for review.
  Future<ReviewItem> reviewItem(int id) async =>
      ReviewItem.fromJson(await _client.get('$_base/submissions/$id') as Map<String, dynamic>);

  /// Accept as a new clip (defaults come from the suggestion), or onto [existingClipId] of the same video.
  /// [length]: the admin's pick; null computes it from the final times (required when it can't be).
  /// The links, [url] (video) and [audioUrl]: null keeps the one the user sent, '' drops it, a link replaces or
  /// adds it. On an existing clip, only a kind of link the clip lacks is added.
  Future<Submission> accept(
    int submissionId, {
    int? existingClipId,
    String? url,
    String? audioUrl,
    String? title,
    String? summary,
    int? startSec,
    int? endSec,
    ClipLength? length,
    List<int>? babIds,
    int? sourceId,
    bool? useVideoPicture,
    String? note,
    int? version,
  }) async =>
      Submission.fromJson(await _client.post('$_base/submissions/$submissionId/accept', {
        'existingClipId': existingClipId,
        'url': url,
        'audioUrl': audioUrl,
        'title': title,
        'summary': summary,
        'startSec': startSec,
        'endSec': endSec,
        'length': length?.name,
        'babIds': babIds,
        'sourceId': sourceId,
        'useVideoPicture': useVideoPicture,
        'note': note,
        'version': version,
      }) as Map<String, dynamic>);

  /// [version]: the suggestion's version the decision is taken on; a newer one (the user changed it) is a 409 with
  /// `errors.version` (doc 39).
  Future<Submission> reject(int submissionId, {String? note, int? version}) async => Submission.fromJson(
        await _client.post('$_base/submissions/$submissionId/reject', {'note': note, 'version': version})
            as Map<String, dynamic>,
      );
}
