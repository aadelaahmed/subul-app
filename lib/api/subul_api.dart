import '../core/api_client.dart';
import '../core/paged.dart';
import '../models/models.dart';
import '../notifications/reminder_config.dart';

/// Every endpoint the public app uses: browsing (no sign-in) and the signed-in user's own actions.
class SubulApi {
  SubulApi(this._client);

  final ApiClient _client;

  /// A path the server gave (a picture kept there: `/api/v1/videos/3/picture?v=…`) as a full address.
  Uri serverUrl(String path) => _client.resolve(path);

  // ---------------------------------------------------------------- Browse (public)

  /// Published abwab for the home screen, in the admin's order.
  Future<List<Bab>> babs() async =>
      (await _client.get('/api/v1/babs') as List).map((e) => Bab.fromJson(e as Map<String, dynamic>)).toList();

  Future<Bab> bab(String slug) async =>
      Bab.fromJson(await _client.get('/api/v1/babs/${Uri.encodeComponent(slug)}') as Map<String, dynamic>);

  /// Clips in a bab, in order. Pass the previous page's `nextCursor` to load more, with the same
  /// [length]: null lists every clip, otherwise only that kind.
  Future<BabClips> babClips(String slug, {ClipLength? length, String? cursor, int? limit}) async =>
      BabClips.fromJson(
        await _client.get('/api/v1/babs/${Uri.encodeComponent(slug)}/clips',
            query: {'length': length?.name, 'cursor': cursor, 'limit': limit}) as Map<String, dynamic>,
      );

  /// The newest broadcast of the last week for the home screen (N18); null when there is none (204).
  Future<Announcement?> announcement() async {
    final json = await _client.get('/api/v1/announcement');
    return json is Map<String, dynamic> ? Announcement.fromJson(json) : null;
  }

  /// This phone gets the signed-in account's personal notifications (N19): its Firebase token, in the body.
  Future<void> registerPushDevice(String token, String platform) =>
      _client.put('/api/v1/me/push-device', {'token': token, 'platform': platform});

  /// This phone stops getting them (switched off, or before signing out).
  Future<void> unregisterPushDevice(String token) => _client.post('/api/v1/me/push-device/delete', {'token': token});

  Future<Clip> clip(int id) async => Clip.fromJson(await _client.get('/api/v1/clips/$id') as Map<String, dynamic>);

  Future<List<Source>> sources() async => (await _client.get('/api/v1/sources') as List)
      .map((e) => Source.fromJson(e as Map<String, dynamic>))
      .toList();

  /// Published clips from one source, newest first.
  Future<Paged<Clip>> sourceClips(int sourceId, {String? cursor, int? limit}) async => Paged.fromJson(
        await _client.get('/api/v1/sources/$sourceId/clips', query: {'cursor': cursor, 'limit': limit})
            as Map<String, dynamic>,
        Clip.fromJson,
      );

  /// The minutes behind قصير / متوسط / طويل (public, set on the server).
  Future<LengthBands> lengthBands() async =>
      LengthBands.fromJson(await _client.get('/api/v1/clip-lengths') as Map<String, dynamic>);

  /// Which sites go in the video field and which in the audio field (public, set on the server).
  Future<LinkSites> linkSites() async =>
      LinkSites.fromJson(await _client.get('/api/v1/link-sites') as Map<String, dynamic>);

  /// Wording, days and default time of the phone's reminders (public).
  Future<ReminderConfig> reminders() async =>
      ReminderConfig.fromJson(await _client.get('/api/v1/reminders') as Map<String, dynamic>);

  // ---------------------------------------------------------------- Sign-in

  /// Exchange a Google ID token (from google_sign_in) for our access token.
  Future<LoginResponse> signInWithGoogle(String idToken) async => LoginResponse.fromJson(
        await _client.post('/api/v1/auth/google', {'idToken': idToken}) as Map<String, dynamic>,
      );

  /// Exchange an Apple identity token. Apple sends the name only on the first sign-in, so pass it then.
  Future<LoginResponse> signInWithApple(String idToken, {String? displayName}) async => LoginResponse.fromJson(
        await _client.post('/api/v1/auth/apple', {'idToken': idToken, 'displayName': displayName})
            as Map<String, dynamic>,
      );

  /// Development only: works when the backend runs with the dev profile, 404 otherwise.
  Future<LoginResponse> devSignIn(String name, {bool admin = false}) async => LoginResponse.fromJson(
        await _client.post('/api/v1/auth/dev', {'name': name, 'admin': admin}) as Map<String, dynamic>,
      );

  Future<Me> me() async => Me.fromJson(await _client.get('/api/v1/me') as Map<String, dynamic>);

  /// Deletes the signed-in account and its suggestions. Clips accepted from them stay, unlinked.
  Future<void> deleteMe() => _client.delete('/api/v1/me');

  // ---------------------------------------------------------------- Suggestions (signed in)

  /// Suggest a clip for a bab, with a video link ([url]), an audio link ([audioUrl]) or both; at least one.
  /// [reason] (why it fits) is optional. A start time written in the
  /// link (?t=90) is used when [startSec] is null. Short, medium or long is not the sender's to choose:
  /// the server computes it. 429 when today's limit is reached.
  Future<MySubmission> suggest({
    String? url,
    String? audioUrl,
    required int babId,
    String? reason,
    int? startSec,
    int? endSec,
    String? title,
  }) async =>
      MySubmission.fromJson(await _client.post('/api/v1/submissions', {
        'url': url,
        'audioUrl': audioUrl,
        'babId': babId,
        'reason': reason,
        'title': title,
        'startSec': startSec,
        'endSec': endSec,
      }) as Map<String, dynamic>);

  /// Changes my suggestion while it waits for review (doc 39): everything, as when sending it. 409 once reviewed.
  Future<MySubmission> editSuggestion(
    int id, {
    String? url,
    String? audioUrl,
    required int babId,
    String? reason,
    int? startSec,
    int? endSec,
    String? title,
  }) async =>
      MySubmission.fromJson(await _client.put('/api/v1/me/submissions/$id', {
        'url': url,
        'audioUrl': audioUrl,
        'babId': babId,
        'reason': reason,
        'title': title,
        'startSec': startSec,
        'endSec': endSec,
      }) as Map<String, dynamic>);

  /// My suggestions, newest first.
  Future<Paged<MySubmission>> mySuggestions({String? cursor, int? limit}) async => Paged.fromJson(
        await _client.get('/api/v1/me/submissions', query: {'cursor': cursor, 'limit': limit})
            as Map<String, dynamic>,
        MySubmission.fromJson,
      );
}
