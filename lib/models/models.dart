// The JSON shapes the Subul backend returns, one class per shape.
// Field names match the API exactly; nullable fields are the ones the API may send as null.

import '../common/playlists.dart';

int? _int(Object? v) => v == null ? null : (v as num).toInt();

DateTime? _date(Object? v) => v == null ? null : DateTime.parse(v as String);

List<int> _ints(Object? v) => (v as List? ?? const []).map((e) => (e as num).toInt()).toList();

/// Shown for a person whose name we don't know. Arabic for "user"; the server uses the same word.
const unnamedUser = 'مستخدم';

/// A person's name. Never throws and never empty: the server should always send one, but an older
/// server (or a provider that gave no name) may send null or blank.
String _name(Object? v) {
  final name = v is String ? v.trim() : '';
  return name.isEmpty ? unnamedUser : name;
}

/// How long a clip is to watch. The person suggesting chooses it, and the admin chooses it for clips
/// they add and can change it; nothing guesses it. The API sends 'short', 'medium' or 'long'.
/// The minutes in the hints come from the server ([LengthBands]).
enum ClipLength {
  short,
  medium,
  long;

  /// The tag on a clip card.
  String get label => switch (this) {
        short => 'قصير',
        medium => 'متوسط',
        long => 'طويل',
      };

  /// The choice in forms.
  String get choice => switch (this) {
        short => 'مقطع قصير',
        medium => 'مقطع متوسط',
        long => 'فيديو طويل',
      };

  /// One line under [choice] saying what it means, with the server's minutes.
  String hint(LengthBands bands) => switch (this) {
        short => 'أقل من ${_minutes(bands.shortUnderMinutes)}',
        medium => 'من ${bands.shortUnderMinutes} إلى ${_minutes(bands.longOverMinutes)}',
        long => 'أكثر من ${_minutes(bands.longOverMinutes)}: درس أو حلقة كاملة',
      };

  /// "8 دقائق", "45 دقيقة", with the Arabic counting rule.
  static String _minutes(int m) => switch (m) {
        1 => 'دقيقة واحدة',
        2 => 'دقيقتين',
        >= 3 && <= 10 => '$m دقائق',
        _ => '$m دقيقة',
      };

  /// The bab filter's chip.
  String get plural => switch (this) {
        short => 'قصيرة',
        medium => 'متوسطة',
        long => 'طويلة',
      };

  /// Null for null or a value this app does not know.
  static ClipLength? parse(Object? v) => values.where((l) => l.name == v).firstOrNull;
}

/// Where short ends and long starts, in minutes (GET /api/v1/clip-lengths, set on the server):
/// under [shortUnderMinutes] is short, over [longOverMinutes] is long, between is medium.
class LengthBands {
  const LengthBands({required this.shortUnderMinutes, required this.longOverMinutes});

  /// The server's defaults; used until the server answers, and offline.
  static const defaults = LengthBands(shortUnderMinutes: 8, longOverMinutes: 45);

  final int shortUnderMinutes;
  final int longOverMinutes;

  /// Missing or nonsensical values fall back to [defaults].
  factory LengthBands.fromJson(Map<String, dynamic> j) {
    final short = _int(j['shortUnderMinutes']) ?? 0, long = _int(j['longOverMinutes']) ?? 0;
    if (short < 1 || long < short) return defaults;
    return LengthBands(shortUnderMinutes: short, longOverMinutes: long);
  }

  /// Short-form links: YouTube Shorts, TikTok, Instagram and Facebook Reels. Always short.
  static final _shortForm = RegExp(
      r'(^|//|\.)(youtube\.com/shorts/|tiktok\.com/|instagram\.com/([^/?#]+/)?reels?/|instagr\.am/([^/?#]+/)?reels?/|facebook\.com/reel/)',
      caseSensitive: false);

  /// The server's rule (ClipLengths.java), for showing what it will compute before saving: a short-form
  /// [url] is short; otherwise the span ([endSec], or without one [durationSec], minus [startSec]). Null
  /// when the span can't be known; the server then needs the admin to pick.
  ClipLength? classify({int? durationSec, required int startSec, int? endSec, String? url}) {
    if (isPlaylistLink(url)) return ClipLength.long; // a whole playlist (N17), as on the server
    if (url != null && _shortForm.hasMatch(url)) return ClipLength.short;
    final stop = endSec ?? durationSec;
    if (stop == null) return null;
    final span = stop - startSec;
    if (span < shortUnderMinutes * 60) return ClipLength.short;
    return span <= longOverMinutes * 60 ? ClipLength.medium : ClipLength.long;
  }

  @override
  bool operator ==(Object other) =>
      other is LengthBands && other.shortUnderMinutes == shortUnderMinutes && other.longOverMinutes == longOverMinutes;

  @override
  int get hashCode => Object.hash(shortUnderMinutes, longOverMinutes);
}

/// A bab (topic) as the home screen shows it.
class Bab {
  const Bab({
    required this.id,
    required this.slug,
    required this.name,
    this.description,
    required this.clipCount,
    this.shortCount = 0,
    this.mediumCount = 0,
    int? longCount,
  }) : longCount = longCount ?? clipCount - shortCount - mediumCount;

  final int id;
  final String slug;
  final String name;
  final String? description;
  final int clipCount;

  /// How many of [clipCount] are of each length. An older server sends none: all count as long, so the
  /// bab screen shows no filter.
  final int shortCount;
  final int mediumCount;
  final int longCount;

  int countOf(ClipLength? length) => switch (length) {
        null => clipCount,
        ClipLength.short => shortCount,
        ClipLength.medium => mediumCount,
        ClipLength.long => longCount,
      };

  /// The lengths that have clips here, in order.
  List<ClipLength> get lengths => [for (final l in ClipLength.values) if (countOf(l) > 0) l];

  /// The bab screen offers the length filter only when there is something to filter.
  bool get hasSeveralLengths => lengths.length > 1;

  factory Bab.fromJson(Map<String, dynamic> j) {
    final clipCount = _int(j['clipCount']) ?? 0;
    final shortCount = _int(j['shortCount']) ?? 0;
    final mediumCount = _int(j['mediumCount']) ?? 0;
    return Bab(
      id: _int(j['id'])!,
      slug: j['slug'] as String,
      name: j['name'] as String,
      description: j['description'] as String?,
      clipCount: clipCount,
      shortCount: shortCount,
      mediumCount: mediumCount,
      longCount: _int(j['longCount']) ?? clipCount - shortCount - mediumCount,
    );
  }
}

class VideoInfo {
  const VideoInfo({
    required this.id,
    required this.platform,
    this.title,
    this.channelTitle,
    this.durationSec,
    this.thumbnailUrl,
  });

  final int id;
  final String platform;
  final String? title;
  final String? channelTitle;
  final int? durationSec;
  final String? thumbnailUrl;

  factory VideoInfo.fromJson(Map<String, dynamic> j) => VideoInfo(
        id: _int(j['id'])!,
        platform: j['platform'] as String,
        title: j['title'] as String?,
        channelTitle: j['channelTitle'] as String?,
        durationSec: _int(j['durationSec']),
        thumbnailUrl: j['thumbnailUrl'] as String?,
      );
}

class SourceInfo {
  const SourceInfo({required this.id, required this.name});

  final int id;
  final String name;

  factory SourceInfo.fromJson(Map<String, dynamic> j) => SourceInfo(id: _int(j['id'])!, name: j['name'] as String);
}

/// Which field a link goes in: a video link (to watch) or an audio link (to listen to).
enum LinkKind {
  video,
  audio;

  /// The request field for this kind of link, and the field its server errors come back on.
  String get field => this == video ? 'url' : 'audioUrl';

  static LinkKind parse(Object? v) => v == 'audio' ? audio : video;
}

/// One way to follow a clip: its video link or its audio link. A clip has one or both.
class ClipLink {
  const ClipLink({
    required this.kind,
    required this.site,
    required this.url,
    required this.openUrl,
    this.opensAtStart = true,
  });

  final LinkKind kind;

  /// The site's short name, to name the app in words: youtube, youtube-music, soundcloud, spotify, facebook... or,
  /// for a site the app has no Arabic name for, its domain (e.g. example.com).
  final String site;

  /// The plain link (no time), as the admin edits it.
  final String url;

  /// Opens at the clip's start when [opensAtStart]. Built by the server.
  final String openUrl;
  final bool opensAtStart;

  bool get isAudio => kind == LinkKind.audio;

  factory ClipLink.fromJson(Map<String, dynamic> j) => ClipLink(
        kind: LinkKind.parse(j['kind']),
        site: j['site'] as String? ?? '',
        url: j['url'] as String? ?? j['openUrl'] as String,
        openUrl: j['openUrl'] as String,
        opensAtStart: j['opensAtStart'] as bool? ?? true,
      );
}

/// A clip: part of a video (or of an audio recording), from [startSec] to [endSec] (null = to the end).
class Clip {
  const Clip({
    required this.id,
    required this.title,
    this.summary,
    required this.startSec,
    this.endSec,
    required this.openUrl,
    this.opensAtStart = true,
    this.length = ClipLength.long,
    required this.video,
    this.source,
    this.links = const [],
    this.useVideoPicture = true,
    this.ownPicture,
  });

  final int id;
  final String title;
  final String? summary;
  final int startSec;
  final int? endSec;

  /// Opens the video at [startSec] when [opensAtStart]. Built by the server: the app never builds links.
  final String openUrl;

  /// False when the site cannot link to a time (e.g. TikTok): [openUrl] then opens the video at its
  /// beginning, so the app must not promise "watch from minute X".
  final bool opensAtStart;

  /// Short, medium or long, as the admin set it.
  final ClipLength length;

  /// The main link's details (the video link's, or the audio link's when there is no video link).
  final VideoInfo video;
  final SourceInfo? source;

  /// Its video link and its audio link, the video one first; one or both. Empty only from a server older
  /// than audio links: use [ways], which falls back to the one link such a server sends.
  final List<ClipLink> links;

  /// The ways to follow this clip, one button each: never empty.
  List<ClipLink> get ways => links.isNotEmpty
      ? links
      : [
          ClipLink(
            kind: LinkKind.video,
            site: video.platform == 'youtube' ? 'youtube' : '',
            url: openUrl,
            openUrl: openUrl,
            opensAtStart: opensAtStart,
          ),
        ];

  ClipLink? get videoLink => ways.where((l) => !l.isAudio).firstOrNull;
  ClipLink? get audioLink => ways.where((l) => l.isAudio).firstOrNull;

  /// Its main link is a whole playlist (N17): no times, «قائمة تشغيل» instead of the length.
  bool get isPlaylist => isPlaylistLink(ways.first.url);

  /// Whether the clip shows its link's picture (the admin's «استخدم صورة الفيديو»). Off: Subul's own picture.
  /// The public API already leaves the picture out when it is off; admin views keep it, to show it in the editor.
  final bool useVideoPicture;

  /// The picture an admin gave this clip (doc 38), as a path on the server (`/api/v1/clips/12/picture?v=…`), or null.
  /// It comes before the link's picture, whatever the switch says.
  final String? ownPicture;

  /// The picture to show for this clip: its own, else the link's (unless switched off); null means Subul's own
  /// picture. A path starting with '/' is on the server ([VideoThumb] puts the API address in front).
  String? get picture => ownPicture ?? (useVideoPicture ? video.thumbnailUrl : null);

  /// Length in seconds, when the end is known.
  int? get lengthSec {
    final end = endSec ?? video.durationSec;
    return end == null ? null : end - startSec;
  }

  factory Clip.fromJson(Map<String, dynamic> j) {
    final video = VideoInfo.fromJson(j['video'] as Map<String, dynamic>);
    final startSec = _int(j['startSec']) ?? 0;
    return Clip(
      id: _int(j['id'])!,
      title: j['title'] as String,
      summary: j['summary'] as String?,
      startSec: startSec,
      endSec: _int(j['endSec']),
      openUrl: j['openUrl'] as String,
      // Servers before Task 3 don't send it; they only put the start time in YouTube links.
      opensAtStart: j['opensAtStart'] as bool? ?? (startSec == 0 || video.platform == 'youtube'),
      // Servers before the flag don't send it.
      length: ClipLength.parse(j['length']) ?? ClipLength.long,
      video: video,
      source: j['source'] == null ? null : SourceInfo.fromJson(j['source'] as Map<String, dynamic>),
      links: (j['links'] as List? ?? const []).map((e) => ClipLink.fromJson(e as Map<String, dynamic>)).toList(),
      // Servers before the picture switch don't send it: every clip showed its link's picture.
      useVideoPicture: j['useVideoPicture'] as bool? ?? true,
      ownPicture: j['ownPicture'] as String?,
    );
  }
}

/// Which sites are accepted for a clip's video link and for its audio link (GET /api/v1/link-sites, set on the
/// server). An entry covers its subdomains; when a site matches both lists the most specific entry decides
/// (music.youtube.com is audio while youtube.com is video). '*' stands for any other site.
class LinkSites {
  const LinkSites({required this.video, required this.audio});

  /// The server's defaults, used until it answers.
  static const defaults = LinkSites(
    video: ['youtube.com', 'facebook.com', 'instagram.com', 'tiktok.com'],
    audio: ['soundcloud.com', 'spotify.com', 'music.youtube.com'],
  );

  final List<String> video;
  final List<String> audio;

  factory LinkSites.fromJson(Map<String, dynamic> j) => LinkSites(
        video: (j['video'] as List? ?? const []).map((e) => '$e').toList(),
        audio: (j['audio'] as List? ?? const []).map((e) => '$e').toList(),
      );

  /// Short-link and other names of a site, as the server reads them.
  static const _siteOf = {
    'youtu.be': 'youtube.com',
    'youtube-nocookie.com': 'youtube.com',
    'fb.watch': 'facebook.com',
    'fb.com': 'facebook.com',
    'instagr.am': 'instagram.com',
    'spotify.link': 'spotify.com',
    'twitter.com': 'x.com',
  };

  /// The site of a pasted link (lower-case, without www.), or null when it is not a web link.
  static String? hostOf(String link) {
    var text = link.trim();
    if (text.isEmpty) return null;
    if (!text.contains('://')) text = 'https://$text';
    final host = Uri.tryParse(text)?.host.toLowerCase() ?? '';
    if (!host.contains('.')) return null;
    final bare = host.startsWith('www.') ? host.substring(4) : host;
    return _siteOf[bare] ?? bare;
  }

  /// What a link can be: video, audio, both, or nothing when its site is in neither list (the server decides
  /// then). Same rule as the server.
  Set<LinkKind> kindsOf(String link) {
    final host = hostOf(link);
    if (host == null) return const {};
    final v = _specificity(host, video), a = _specificity(host, audio);
    if (v < 0 && a < 0) return const {};
    if (v == a) return {LinkKind.video, LinkKind.audio};
    return {v > a ? LinkKind.video : LinkKind.audio};
  }

  static int _specificity(String host, List<String> entries) {
    var best = entries.isEmpty || entries.contains('*') ? 0 : -1;
    for (final e in entries) {
      if (e != '*' && (host == e || host.endsWith('.$e')) && e.length > best) best = e.length;
    }
    return best;
  }
}

/// GET /babs/{slug}/clips: the bab plus one page of its clips.
class BabClips {
  const BabClips({required this.bab, required this.items, this.nextCursor});

  final Bab bab;
  final List<Clip> items;
  final String? nextCursor;

  bool get hasMore => nextCursor != null;

  factory BabClips.fromJson(Map<String, dynamic> j) => BabClips(
        bab: Bab.fromJson(j['bab'] as Map<String, dynamic>),
        items: (j['items'] as List).map((e) => Clip.fromJson(e as Map<String, dynamic>)).toList(),
        nextCursor: j['nextCursor'] as String?,
      );
}

/// A show or channel, e.g. the Wa'y podcast.
class Source {
  const Source({required this.id, required this.name, this.url, this.imageUrl, this.description});

  final int id;
  final String name;
  final String? url;
  final String? imageUrl;
  final String? description;

  factory Source.fromJson(Map<String, dynamic> j) => Source(
        id: _int(j['id'])!,
        name: j['name'] as String,
        url: j['url'] as String?,
        imageUrl: j['imageUrl'] as String?,
        description: j['description'] as String?,
      );
}

/// The signed-in user.
class Me {
  const Me({required this.id, required this.displayName, this.email, required this.role});

  final int id;

  /// Never empty: [unnamedUser] when the server has no name.
  final String displayName;
  final String? email;

  /// 'user' or 'admin' (compared case-insensitively).
  final String role;

  bool get isAdmin => role.toLowerCase() == 'admin';

  factory Me.fromJson(Map<String, dynamic> j) => Me(
        id: _int(j['id'])!,
        displayName: _name(j['displayName']),
        email: j['email'] as String?,
        role: j['role'] as String,
      );
}

class LoginResponse {
  const LoginResponse({required this.accessToken, required this.expiresAt, required this.user});

  final String accessToken;
  final DateTime expiresAt;
  final Me user;

  factory LoginResponse.fromJson(Map<String, dynamic> j) => LoginResponse(
        accessToken: j['accessToken'] as String,
        expiresAt: _date(j['expiresAt'])!,
        user: Me.fromJson(j['user'] as Map<String, dynamic>),
      );
}

/// Status of a suggestion.
enum SubmissionStatus {
  pending,
  accepted,
  rejected,
  expired,
  unknown;

  static SubmissionStatus parse(String? s) =>
      SubmissionStatus.values.firstWhere((v) => v.name == s, orElse: () => SubmissionStatus.unknown);
}

/// A suggestion as its sender sees it (no reviewer identity).
class MySubmission {
  const MySubmission({
    required this.id,
    this.url,
    this.audioUrl,
    required this.babId,
    required this.babName,
    this.startSec,
    this.endSec,
    this.length,
    this.reason,
    required this.status,
    required this.createdAt,
    required this.expiresAt,
    this.reviewNote,
    this.clipId,
    this.version = 1,
    this.editedAt,
    this.title,
  });

  final int id;
  /// The video link (to watch) and the audio link (to listen to): one or both.
  final String? url;
  final String? audioUrl;

  /// The links it has, the video one first.
  List<String> get links => [?url, ?audioUrl];

  /// Null once that bab was deleted; [babName] stays (doc 39).
  final int? babId;
  final String babName;
  final int? startSec;
  final int? endSec;

  /// What the sender chose; null from an older server.
  final ClipLength? length;
  /// Why it fits the bab; optional, so null when the sender wrote none.
  final String? reason;
  final SubmissionStatus status;
  final DateTime createdAt;

  /// When an unreviewed suggestion stops waiting (one week after sending).
  final DateTime expiresAt;
  final String? reviewNote;

  /// Set once accepted: the clip it became, or was added to.
  final int? clipId;

  /// An accepted suggestion opens the clip it became, from «اقتراحاتي» (NEXT-TASKS N9).
  bool get opensClip => status == SubmissionStatus.accepted && clipId != null;

  /// Accepted, but its clip was deleted since (doc 39).
  bool get clipGone => status == SubmissionStatus.accepted && clipId == null;

  /// How many times the user sent it or changed it (1: never changed), and the last change.
  final int version;
  final DateTime? editedAt;

  /// The user can still change it: it waits for review and its week has not run out (doc 39).
  bool canEdit(DateTime now) => status == SubmissionStatus.pending && expiresAt.isAfter(now);

  /// The clip title the user gave, if any (N17).
  final String? title;

  /// Its main link is a whole playlist (N17).
  bool get isPlaylist => mainIsPlaylist(url, audioUrl);

  factory MySubmission.fromJson(Map<String, dynamic> j) => MySubmission(
        id: _int(j['id'])!,
        url: j['url'] as String?,
        audioUrl: j['audioUrl'] as String?,
        babId: _int(j['babId']),
        babName: j['babName'] as String? ?? '',
        startSec: _int(j['startSec']),
        endSec: _int(j['endSec']),
        length: ClipLength.parse(j['length']),
        reason: j['reason'] as String?,
        status: SubmissionStatus.parse(j['status'] as String?),
        createdAt: _date(j['createdAt'])!,
        expiresAt: _date(j['expiresAt'])!,
        reviewNote: j['reviewNote'] as String?,
        clipId: _int(j['clipId']),
        version: _int(j['version']) ?? 1,
        editedAt: _date(j['editedAt']),
        title: j['title'] as String?,
      );
}

// ---------------------------------------------------------------- Admin

/// A bab with the fields only admins see.
class AdminBab {
  const AdminBab({
    required this.id,
    required this.slug,
    required this.name,
    this.description,
    required this.sortOrder,
    required this.published,
    required this.clipCount,
  });

  final int id;
  final String slug;
  final String name;
  final String? description;
  final int sortOrder;
  final bool published;
  final int clipCount;

  factory AdminBab.fromJson(Map<String, dynamic> j) => AdminBab(
        id: _int(j['id'])!,
        slug: j['slug'] as String,
        name: j['name'] as String,
        description: j['description'] as String?,
        sortOrder: _int(j['sortOrder']) ?? 0,
        published: j['published'] as bool? ?? false,
        clipCount: _int(j['clipCount']) ?? 0,
      );
}

/// A clip inside a bab, admin view: its order key and whether it is published.
/// A bab a search hit is in: its name, and whether users see it.
class SearchBabRef {
  const SearchBabRef({required this.id, required this.name, required this.published});

  final int id;
  final String name;
  final bool published;

  factory SearchBabRef.fromJson(Map<String, dynamic> j) =>
      SearchBabRef(id: _int(j['id'])!, name: j['name'] as String, published: j['published'] as bool? ?? true);
}

/// A clip the admin's search found: the clip, whether users see it, and the abwab it is in (NEXT-TASKS N8).
class AdminSearchHit {
  const AdminSearchHit({required this.clip, required this.published, required this.babs});

  final Clip clip;
  final bool published;
  final List<SearchBabRef> babs;

  factory AdminSearchHit.fromJson(Map<String, dynamic> j) => AdminSearchHit(
        clip: Clip.fromJson(j['clip'] as Map<String, dynamic>),
        published: j['published'] as bool? ?? true,
        babs: [for (final b in (j['babs'] as List? ?? const [])) SearchBabRef.fromJson(b as Map<String, dynamic>)],
      );
}

/// What the admin's search found: at most the asked number of each kind, and how many there are in all.
class AdminSearch {
  const AdminSearch(
      {required this.query, required this.abwab, required this.abwabTotal, required this.clips, required this.clipsTotal});

  final String query;
  final List<AdminBab> abwab;
  final int abwabTotal;
  final List<AdminSearchHit> clips;
  final int clipsTotal;

  bool get isEmpty => abwab.isEmpty && clips.isEmpty;

  factory AdminSearch.fromJson(Map<String, dynamic> j) {
    final abwab = [for (final b in (j['abwab'] as List? ?? const [])) AdminBab.fromJson(b as Map<String, dynamic>)];
    final clips = [for (final c in (j['clips'] as List? ?? const [])) AdminSearchHit.fromJson(c as Map<String, dynamic>)];
    return AdminSearch(
      query: j['query'] as String? ?? '',
      abwab: abwab,
      abwabTotal: _int(j['abwabTotal']) ?? abwab.length,
      clips: clips,
      clipsTotal: _int(j['clipsTotal']) ?? clips.length,
    );
  }
}

class RankedClip {
  const RankedClip({required this.clip, required this.sortKey, required this.published});

  final Clip clip;
  final int sortKey;
  final bool published;

  factory RankedClip.fromJson(Map<String, dynamic> j) => RankedClip(
        clip: Clip.fromJson(j['clip'] as Map<String, dynamic>),
        sortKey: _int(j['sortKey']) ?? 0,
        published: j['published'] as bool? ?? false,
      );
}

/// A clip plus the fields the public app never sees.
class AdminClip {
  const AdminClip({required this.clip, required this.published, required this.babIds});

  final Clip clip;
  final bool published;
  final List<int> babIds;

  factory AdminClip.fromJson(Map<String, dynamic> j) => AdminClip(
        clip: Clip.fromJson(j['clip'] as Map<String, dynamic>),
        published: j['published'] as bool? ?? false,
        babIds: _ints(j['babIds']),
      );
}

class Video {
  const Video({
    required this.id,
    required this.platform,
    required this.externalId,
    required this.url,
    this.title,
    this.channelTitle,
    this.durationSec,
    this.thumbnailUrl,
    this.sourceId,
    this.fetchedAt,
  });

  final int id;
  final String platform;
  final String externalId;
  final String url;
  final String? title;
  final String? channelTitle;
  final int? durationSec;
  final String? thumbnailUrl;
  final int? sourceId;

  /// Null until YouTube metadata has been fetched.
  final DateTime? fetchedAt;

  factory Video.fromJson(Map<String, dynamic> j) => Video(
        id: _int(j['id'])!,
        platform: j['platform'] as String,
        externalId: j['externalId'] as String,
        url: j['url'] as String,
        title: j['title'] as String?,
        channelTitle: j['channelTitle'] as String?,
        durationSec: _int(j['durationSec']),
        thumbnailUrl: j['thumbnailUrl'] as String?,
        sourceId: _int(j['sourceId']),
        fetchedAt: _date(j['fetchedAt']),
      );
}

class ResolvedVideo {
  const ResolvedVideo({required this.video, this.startSecInLink});

  final Video video;

  /// The start time written in the pasted link (?t=90), if any.
  final int? startSecInLink;

  factory ResolvedVideo.fromJson(Map<String, dynamic> j) => ResolvedVideo(
        video: Video.fromJson(j['video'] as Map<String, dynamic>),
        startSecInLink: _int(j['startSecInLink']),
      );
}

/// A suggestion as the admin reviews it.
class Submission {
  const Submission({
    required this.id,
    required this.userId,
    required this.userName,
    this.url,
    this.audioUrl,
    this.videoKey,
    this.audioKey,
    required this.babId,
    required this.babName,
    this.startSec,
    this.endSec,
    this.length,
    this.reason,
    required this.status,
    required this.createdAt,
    required this.expiresAt,
    this.reviewedBy,
    this.reviewedAt,
    this.reviewNote,
    this.clipId,
    this.version = 1,
    this.editedAt,
    this.title,
  });

  final int id;
  final int userId;
  /// Never empty: [unnamedUser] when the server has no name.
  final String userName;
  /// The video link (to watch) and the audio link (to listen to): one or both.
  final String? url;
  final String? audioUrl;

  /// Same value for every link form of one video, e.g. 'youtube:dQw4w9WgXcQ'; null when there is no video link.
  final String? videoKey;

  /// The same for the audio link; null when there is none.
  final String? audioKey;

  /// Null once that bab was deleted; [babName] stays (doc 39).
  final int? babId;
  final String babName;
  final int? startSec;
  final int? endSec;

  /// What the sender chose; null from an older server.
  final ClipLength? length;
  /// Why it fits the bab; optional, so null when the sender wrote none.
  final String? reason;
  final SubmissionStatus status;
  final DateTime createdAt;
  final DateTime expiresAt;
  final int? reviewedBy;
  final DateTime? reviewedAt;
  final String? reviewNote;
  final int? clipId;

  /// The user's edits (1: as sent). The admin's decision names it, so a newer one is refused (doc 39).
  final int version;
  final DateTime? editedAt;

  /// The clip title the user gave, if any (N17): the review page starts with it.
  final String? title;

  /// Its main link is a whole playlist (N17).
  bool get isPlaylist => mainIsPlaylist(url, audioUrl);

  factory Submission.fromJson(Map<String, dynamic> j) => Submission(
        id: _int(j['id'])!,
        userId: _int(j['userId'])!,
        userName: _name(j['userName']),
        url: j['url'] as String?,
        audioUrl: j['audioUrl'] as String?,
        videoKey: j['videoKey'] as String?,
        audioKey: j['audioKey'] as String?,
        babId: _int(j['babId']),
        babName: j['babName'] as String? ?? '',
        startSec: _int(j['startSec']),
        endSec: _int(j['endSec']),
        length: ClipLength.parse(j['length']),
        reason: j['reason'] as String?,
        status: SubmissionStatus.parse(j['status'] as String?),
        createdAt: _date(j['createdAt'])!,
        expiresAt: _date(j['expiresAt'])!,
        reviewedBy: _int(j['reviewedBy']),
        reviewedAt: _date(j['reviewedAt']),
        reviewNote: j['reviewNote'] as String?,
        clipId: _int(j['clipId']),
        version: _int(j['version']) ?? 1,
        editedAt: _date(j['editedAt']),
        title: j['title'] as String?,
      );
}

/// One suggestion in the review list (doc 39): the link's picture (null: Subul's own) and how many suggestions in the
/// list share its link.
class ReviewRow {
  const ReviewRow({required this.submission, this.picture, this.sameLinkCount = 1});

  final Submission submission;
  final String? picture;
  final int sameLinkCount;

  factory ReviewRow.fromJson(Map<String, dynamic> j) => ReviewRow(
        submission: Submission.fromJson(j['submission'] as Map<String, dynamic>),
        picture: j['picture'] as String?,
        sameLinkCount: _int(j['sameLinkCount']) ?? 1,
      );
}

/// One suggestion opened for review: as in the list, with the clips we already have from its links.
class ReviewItem {
  const ReviewItem({required this.submission, this.picture, this.sameLinkCount = 1, this.existingClips = const []});

  final Submission submission;
  final String? picture;
  final int sameLinkCount;
  final List<ExistingClip> existingClips;

  factory ReviewItem.fromJson(Map<String, dynamic> j) => ReviewItem(
        submission: Submission.fromJson(j['submission'] as Map<String, dynamic>),
        picture: j['picture'] as String?,
        sameLinkCount: _int(j['sameLinkCount']) ?? 1,
        existingClips: (j['existingClips'] as List? ?? const [])
            .map((e) => ExistingClip.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// What deleting abwab does, or would do (a dry run): how many abwab, and how many clips go with them.
class DeleteResult {
  const DeleteResult({required this.babs, required this.clips});

  final int babs;
  final int clips;

  factory DeleteResult.fromJson(Map<String, dynamic> j) =>
      DeleteResult(babs: _int(j['babs']) ?? 0, clips: _int(j['clips']) ?? 0);
}

/// A clip that already exists for the video being reviewed.
class ExistingClip {
  const ExistingClip({
    required this.videoKey,
    required this.clipId,
    required this.title,
    this.startSec = 0,
    this.endSec,
    this.published = true,
    this.babs = const [],
    this.durationSec,
  });

  final String videoKey;
  final int clipId;
  final String title;

  /// What the admin compares on the review page (doc 41): the clip's minutes, whether users see it, its abwab' names,
  /// and the length of the episode it was matched by (null when unknown).
  final int startSec;
  final int? endSec;
  final bool published;
  final List<String> babs;
  final int? durationSec;

  factory ExistingClip.fromJson(Map<String, dynamic> j) => ExistingClip(
        videoKey: j['videoKey'] as String,
        clipId: _int(j['clipId'])!,
        title: j['title'] as String,
        startSec: _int(j['startSec']) ?? 0,
        endSec: _int(j['endSec']),
        published: j['published'] as bool? ?? true,
        babs: [for (final b in (j['babs'] as List? ?? const [])) b as String],
        durationSec: _int(j['durationSec']),
      );
}

/// All suggestions for one video, so every reason is read together.
class ReviewGroup {
  const ReviewGroup({
    required this.videoKey,
    required this.count,
    this.earliestExpiresAt,
    required this.existingClips,
    required this.items,
  });

  final String videoKey;
  final int count;
  final DateTime? earliestExpiresAt;
  final List<ExistingClip> existingClips;
  final List<Submission> items;

  factory ReviewGroup.fromJson(Map<String, dynamic> j) => ReviewGroup(
        videoKey: j['videoKey'] as String,
        count: _int(j['count']) ?? 0,
        earliestExpiresAt: _date(j['earliestExpiresAt']),
        existingClips: (j['existingClips'] as List? ?? const [])
            .map((e) => ExistingClip.fromJson(e as Map<String, dynamic>))
            .toList(),
        items: (j['items'] as List).map((e) => Submission.fromJson(e as Map<String, dynamic>)).toList(),
      );
}

// ---------------------------------------------------------------- Broadcasts (NEXT-TASKS N18)

/// The newest broadcast of the last week, as the home screen shows it. [clipId]: the clip it opens, if any.
class Announcement {
  const Announcement({required this.id, required this.title, required this.body, this.clipId, required this.sentAt});

  final int id;
  final String title;
  final String body;
  final int? clipId;
  final DateTime sentAt;

  factory Announcement.fromJson(Map<String, dynamic> j) => Announcement(
        id: _int(j['id'])!,
        title: j['title'] as String? ?? '',
        body: j['body'] as String? ?? '',
        clipId: _int(j['clipId']),
        sentAt: _date(j['sentAt'])!,
      );
}

/// A broadcast as the admin sees it: [pushed] false with [pushError] when the phones were not reached.
class AdminBroadcast {
  const AdminBroadcast({
    required this.id,
    required this.title,
    required this.body,
    this.clipId,
    this.clipTitle,
    required this.sentAt,
    required this.pushed,
    this.pushError,
  });

  final int id;
  final String title;
  final String body;
  final int? clipId;
  final String? clipTitle;
  final DateTime sentAt;
  final bool pushed;
  final String? pushError;

  factory AdminBroadcast.fromJson(Map<String, dynamic> j) => AdminBroadcast(
        id: _int(j['id'])!,
        title: j['title'] as String? ?? '',
        body: j['body'] as String? ?? '',
        clipId: _int(j['clipId']),
        clipTitle: j['clipTitle'] as String?,
        sentAt: _date(j['sentAt'])!,
        pushed: j['pushed'] as bool? ?? false,
        pushError: j['pushError'] as String?,
      );
}
