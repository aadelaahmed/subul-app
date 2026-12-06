// The JSON shapes the Subul backend returns, one class per shape.
// Field names match the API exactly; nullable fields are the ones the API may send as null.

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

/// Short (a few minutes, or a Short, Reel or TikTok) or long (a lesson or an episode).
/// The person suggesting chooses; admins can change it. The API sends 'short' or 'long'.
enum ClipLength {
  short,
  long;

  /// Up to this many seconds counts as short: the most YouTube allows for a Short. Same as the server.
  static const shortMaxSec = 180;

  /// The chip on a clip card.
  String get label => this == short ? 'قصير' : 'طويل';

  /// The choice in forms and the bab filter.
  String get choice => this == short ? 'مقطع قصير' : 'فيديو طويل';

  /// One line under [choice] saying what it means.
  String get hint => this == short ? 'دقائق قليلة، أو Shorts أو Reels' : 'درس أو حلقة كاملة';

  /// Null for null or a value this app does not know.
  static ClipLength? parse(Object? v) => switch (v) {
        'short' => short,
        'long' => long,
        _ => null,
      };

  static final _shortFormLink = RegExp(
    r'(^|//|\.)(youtube\.com/shorts/|tiktok\.com/|instagram\.com/([^/?#]+/)?reels?/'
    r'|instagr\.am/([^/?#]+/)?reels?/|facebook\.com/reel/)',
    caseSensitive: false,
  );

  /// A YouTube Short, a TikTok, an Instagram Reel or a Facebook Reel. Same rule as the server.
  static bool isShortFormLink(String url) => _shortFormLink.hasMatch(url.trim());

  /// The server's guess when nobody chose (ClipLength.guess there): short-form links, and anything
  /// known to last [shortMaxSec] seconds or less, are short. Unknown length counts as long.
  static ClipLength guess(String url, {int? startSec, int? endSec, int? durationSec}) {
    if (isShortFormLink(url)) return short;
    final end = endSec ?? durationSec;
    return end != null && end - (startSec ?? 0) <= shortMaxSec ? short : long;
  }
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
    int? longCount,
  }) : longCount = longCount ?? clipCount - shortCount;

  final int id;
  final String slug;
  final String name;
  final String? description;
  final int clipCount;

  /// How many of [clipCount] are short and long. An older server sends neither: all count as long,
  /// so the bab screen shows no filter.
  final int shortCount;
  final int longCount;

  /// The bab screen offers the short/long filter only when there is something to filter.
  bool get hasBothLengths => shortCount > 0 && longCount > 0;

  int countOf(ClipLength? length) => switch (length) {
        null => clipCount,
        ClipLength.short => shortCount,
        ClipLength.long => longCount,
      };

  factory Bab.fromJson(Map<String, dynamic> j) {
    final clipCount = _int(j['clipCount']) ?? 0;
    final shortCount = _int(j['shortCount']) ?? 0;
    return Bab(
      id: _int(j['id'])!,
      slug: j['slug'] as String,
      name: j['name'] as String,
      description: j['description'] as String?,
      clipCount: clipCount,
      shortCount: shortCount,
      longCount: _int(j['longCount']) ?? clipCount - shortCount,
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

/// A clip: part of a video, from [startSec] to [endSec] (null = to the end).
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

  /// Short or long, as the admin set it.
  final ClipLength length;
  final VideoInfo video;
  final SourceInfo? source;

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
      // Servers before the flag don't send it; guess the way the server would.
      length: ClipLength.parse(j['length']) ??
          ClipLength.guess(j['openUrl'] as String,
              startSec: startSec, endSec: _int(j['endSec']), durationSec: video.durationSec),
      video: video,
      source: j['source'] == null ? null : SourceInfo.fromJson(j['source'] as Map<String, dynamic>),
    );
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
    required this.url,
    required this.babId,
    required this.babName,
    this.startSec,
    this.endSec,
    this.length,
    required this.reason,
    required this.status,
    required this.createdAt,
    required this.expiresAt,
    this.reviewNote,
    this.clipId,
  });

  final int id;
  final String url;
  final int babId;
  final String babName;
  final int? startSec;
  final int? endSec;

  /// What the sender chose; null from an older server.
  final ClipLength? length;
  final String reason;
  final SubmissionStatus status;
  final DateTime createdAt;

  /// When an unreviewed suggestion stops waiting (one week after sending).
  final DateTime expiresAt;
  final String? reviewNote;

  /// Set once accepted: the clip it became, or was added to.
  final int? clipId;

  factory MySubmission.fromJson(Map<String, dynamic> j) => MySubmission(
        id: _int(j['id'])!,
        url: j['url'] as String,
        babId: _int(j['babId'])!,
        babName: j['babName'] as String,
        startSec: _int(j['startSec']),
        endSec: _int(j['endSec']),
        length: ClipLength.parse(j['length']),
        reason: j['reason'] as String,
        status: SubmissionStatus.parse(j['status'] as String?),
        createdAt: _date(j['createdAt'])!,
        expiresAt: _date(j['expiresAt'])!,
        reviewNote: j['reviewNote'] as String?,
        clipId: _int(j['clipId']),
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
    required this.url,
    required this.videoKey,
    required this.babId,
    required this.babName,
    this.startSec,
    this.endSec,
    this.length,
    required this.reason,
    required this.status,
    required this.createdAt,
    required this.expiresAt,
    this.reviewedBy,
    this.reviewedAt,
    this.reviewNote,
    this.clipId,
  });

  final int id;
  final int userId;
  /// Never empty: [unnamedUser] when the server has no name.
  final String userName;
  final String url;

  /// Same value for every link form of one video, e.g. 'youtube:dQw4w9WgXcQ'.
  final String videoKey;
  final int babId;
  final String babName;
  final int? startSec;
  final int? endSec;

  /// What the sender chose (or the server guessed for an older app); null from an older server.
  final ClipLength? length;
  final String reason;
  final SubmissionStatus status;
  final DateTime createdAt;
  final DateTime expiresAt;
  final int? reviewedBy;
  final DateTime? reviewedAt;
  final String? reviewNote;
  final int? clipId;

  factory Submission.fromJson(Map<String, dynamic> j) => Submission(
        id: _int(j['id'])!,
        userId: _int(j['userId'])!,
        userName: _name(j['userName']),
        url: j['url'] as String,
        videoKey: j['videoKey'] as String,
        babId: _int(j['babId'])!,
        babName: j['babName'] as String,
        startSec: _int(j['startSec']),
        endSec: _int(j['endSec']),
        length: ClipLength.parse(j['length']),
        reason: j['reason'] as String,
        status: SubmissionStatus.parse(j['status'] as String?),
        createdAt: _date(j['createdAt'])!,
        expiresAt: _date(j['expiresAt'])!,
        reviewedBy: _int(j['reviewedBy']),
        reviewedAt: _date(j['reviewedAt']),
        reviewNote: j['reviewNote'] as String?,
        clipId: _int(j['clipId']),
      );
}

/// A clip that already exists for the video being reviewed.
class ExistingClip {
  const ExistingClip({required this.videoKey, required this.clipId, required this.title});

  final String videoKey;
  final int clipId;
  final String title;

  factory ExistingClip.fromJson(Map<String, dynamic> j) =>
      ExistingClip(videoKey: j['videoKey'] as String, clipId: _int(j['clipId'])!, title: j['title'] as String);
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
