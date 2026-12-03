import 'package:flutter_test/flutter_test.dart';
import 'package:subul/core/paged.dart';
import 'package:subul/models/models.dart';

void main() {
  test('Clip reads every field, including the nested video and source', () {
    final clip = Clip.fromJson({
      'id': 12,
      'title': 'التوكل الحقيقي',
      'summary': 'ملخص',
      'startSec': 754,
      'endSec': 1210,
      'openUrl': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=754s',
      'video': {
        'id': 3,
        'platform': 'youtube',
        'title': 'Wa\'y ep. 12',
        'channelTitle': 'Wa\'y',
        'durationSec': 3600,
        'thumbnailUrl': 'https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg',
      },
      'source': {'id': 1, 'name': 'بودكاست وعي'},
    });
    expect(clip.startSec, 754);
    expect(clip.lengthSec, 456);
    expect(clip.video.durationSec, 3600);
    expect(clip.source!.name, 'بودكاست وعي');
  });

  test('a clip without an end runs to the end of the video, or has no known length', () {
    Map<String, dynamic> json(int? duration) => {
          'id': 1,
          'title': 't',
          'startSec': 100,
          'openUrl': 'u',
          'video': {'id': 1, 'platform': 'youtube', 'durationSec': duration},
        };
    expect(Clip.fromJson(json(600)).lengthSec, 500);
    expect(Clip.fromJson(json(null)).lengthSec, isNull);
    expect(Clip.fromJson(json(null)).source, isNull);
  });

  test('LoginResponse and Me', () {
    final r = LoginResponse.fromJson({
      'accessToken': 'jwt',
      'expiresAt': '2026-12-16T18:30:00Z',
      'user': {'id': 4, 'displayName': 'Adel', 'email': null, 'role': 'admin'}, // as the server sends it
    });
    expect(r.user.isAdmin, isTrue);
    expect(Me.fromJson({'id': 5, 'displayName': 'U', 'role': 'user'}).isAdmin, isFalse);
    expect(r.expiresAt.isUtc, isTrue);
  });

  test('a missing or blank name never throws and falls back to "مستخدم"', () {
    expect(Me.fromJson({'id': 5, 'displayName': null, 'role': 'user'}).displayName, unnamedUser);
    expect(Me.fromJson({'id': 5, 'role': 'user'}).displayName, unnamedUser);
    expect(Me.fromJson({'id': 5, 'displayName': '  ', 'role': 'user'}).displayName, unnamedUser);
    expect(Me.fromJson({'id': 5, 'displayName': ' Adel ', 'role': 'user'}).displayName, 'Adel');
    final login = LoginResponse.fromJson({
      'accessToken': 'jwt',
      'expiresAt': '2026-12-16T18:30:00Z',
      'user': {'id': 4, 'displayName': null, 'email': null, 'role': 'user'},
    });
    expect(login.user.displayName, 'مستخدم');
  });

  test('timestamps with an offset and nanoseconds parse', () {
    final s = MySubmission.fromJson({
      'id': 1,
      'url': 'u',
      'babId': 2,
      'babName': 'b',
      'reason': 'r',
      'status': 'accepted',
      'createdAt': '2026-12-02T20:30:00.123456789+02:00',
      'expiresAt': '2026-12-09T18:30:00Z',
      'clipId': 9,
    });
    expect(s.createdAt.toUtc(), DateTime.utc(2026, 12, 2, 18, 30, 0, 123, 456));
    expect(s.status, SubmissionStatus.accepted);
    expect(s.clipId, 9);
  });

  test('an unknown status does not crash older app versions', () {
    expect(SubmissionStatus.parse('archived'), SubmissionStatus.unknown);
  });

  test('ReviewGroup with existing clips and items', () {
    final g = ReviewGroup.fromJson({
      'videoKey': 'youtube:dQw4w9WgXcQ',
      'count': 1,
      'earliestExpiresAt': '2026-12-09T18:30:00Z',
      'existingClips': [
        {'videoKey': 'youtube:dQw4w9WgXcQ', 'clipId': 3, 'title': 'موجود'}
      ],
      'items': [
        {
          'id': 8,
          'userId': 2,
          'userName': 'User',
          'url': 'https://youtu.be/dQw4w9WgXcQ',
          'videoKey': 'youtube:dQw4w9WgXcQ',
          'babId': 1,
          'babName': 'باب',
          'startSec': null,
          'endSec': null,
          'reason': 'سبب',
          'status': 'pending',
          'createdAt': '2026-12-02T18:30:00Z',
          'expiresAt': '2026-12-09T18:30:00Z',
          'reviewedBy': null,
          'reviewedAt': null,
          'reviewNote': null,
          'clipId': null,
        }
      ],
    });
    expect(g.existingClips.single.clipId, 3);
    expect(g.items.single.status, SubmissionStatus.pending);
    expect(g.items.single.userName, 'User');
  });

  test('a review item from a user without a name still loads', () {
    final item = Submission.fromJson({
      'id': 8, 'userId': 2, 'userName': null, 'url': 'https://youtu.be/dQw4w9WgXcQ',
      'videoKey': 'youtube:dQw4w9WgXcQ', 'babId': 1, 'babName': 'باب', 'reason': 'سبب', 'status': 'pending',
      'createdAt': '2026-12-02T18:30:00Z', 'expiresAt': '2026-12-09T18:30:00Z',
    });
    expect(item.userName, unnamedUser);
  });

  test('AdminClip and RankedClip', () {
    final clip = {
      'id': 1,
      'title': 't',
      'startSec': 0,
      'openUrl': 'u',
      'video': {'id': 1, 'platform': 'youtube'},
    };
    expect(AdminClip.fromJson({'clip': clip, 'published': false, 'babIds': [1, 2]}).babIds, [1, 2]);
    expect(RankedClip.fromJson({'clip': clip, 'sortKey': 1000, 'published': true}).sortKey, 1000);
  });

  group('Clip.opensAtStart (Task 3)', () {
    Map<String, dynamic> clip({required String platform, int start = 90, bool? opensAtStart}) => {
          'id': 1, 'title': 'T', 'startSec': start, 'openUrl': 'u',
          'opensAtStart': ?opensAtStart,
          'video': {'id': 2, 'platform': platform},
        };

    test('is read when the server sends it', () {
      expect(Clip.fromJson(clip(platform: 'other', opensAtStart: false)).opensAtStart, isFalse);
      expect(Clip.fromJson(clip(platform: 'other', opensAtStart: true)).opensAtStart, isTrue);
    });

    test('an older server that does not send it: only YouTube links carried the start', () {
      expect(Clip.fromJson(clip(platform: 'youtube')).opensAtStart, isTrue);
      expect(Clip.fromJson(clip(platform: 'other')).opensAtStart, isFalse);
      expect(Clip.fromJson(clip(platform: 'other', start: 0)).opensAtStart, isTrue);
    });
  });

  test('pages: a cursor means more, null means the last page', () {
    final more = BabClips.fromJson({
      'bab': {'id': 1, 'slug': 's', 'name': 'n', 'clipCount': 3},
      'items': [],
      'nextCursor': 'abc',
    });
    expect(more.hasMore, isTrue);
    expect(more.nextCursor, 'abc');
    final last = Paged.fromJson({'items': [], 'nextCursor': null}, (j) => j);
    expect(last.hasMore, isFalse);
    expect(last.items, isEmpty);
  });

  test('every suggestion status, and unknown or missing ones', () {
    expect(SubmissionStatus.parse('pending'), SubmissionStatus.pending);
    expect(SubmissionStatus.parse('accepted'), SubmissionStatus.accepted);
    expect(SubmissionStatus.parse('rejected'), SubmissionStatus.rejected);
    expect(SubmissionStatus.parse('expired'), SubmissionStatus.expired);
    expect(SubmissionStatus.parse('archived'), SubmissionStatus.unknown);
    expect(SubmissionStatus.parse(null), SubmissionStatus.unknown);
  });

  test('optional fields may be missing or null', () {
    final source = Source.fromJson({'id': 1, 'name': 'بودكاست وعي'});
    expect(source.url, isNull);
    expect(source.description, isNull);
    final ranked = RankedClip.fromJson({
      'clip': {'id': 1, 'title': 'T', 'openUrl': 'u', 'video': {'id': 2, 'platform': 'youtube'}},
    });
    expect(ranked.sortKey, 0);
    expect(ranked.published, isFalse);
    expect(ranked.clip.startSec, 0);
    expect(ranked.clip.endSec, isNull);
    expect(ranked.clip.lengthSec, isNull);
  });

  test('roles are compared without case', () {
    expect(Me.fromJson({'id': 1, 'displayName': 'A', 'role': 'ADMIN'}).isAdmin, isTrue);
    expect(Me.fromJson({'id': 1, 'displayName': 'A', 'role': 'user'}).isAdmin, isFalse);
  });
}
