import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:subul/api/subul_api.dart';
import 'package:subul/core/api_client.dart';
import 'package:subul/core/api_exception.dart';

/// A response whose body is UTF-8 JSON, like the backend sends.
http.Response jsonResponse(Object? body, int status, {String type = 'application/json'}) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': type});

void main() {
  final base = Uri.parse('http://localhost:8080/');

  group('requests', () {
    test('builds URLs without a double slash and drops null query values', () {
      final client = ApiClient(baseUrl: base);
      expect(client.uri('/api/v1/babs/tawba/clips', {'cursor': null, 'limit': 10}).toString(),
          'http://localhost:8080/api/v1/babs/tawba/clips?limit=10');
      expect(client.uri('/api/v1/babs', {}).toString(), 'http://localhost:8080/api/v1/babs');
    });

    test('keeps a path prefix in the base URL', () {
      final client = ApiClient(baseUrl: Uri.parse('https://example.com/subul'));
      expect(client.uri('/api/v1/babs').toString(), 'https://example.com/subul/api/v1/babs');
    });

    test('sends the token and JSON body when there are some', () async {
      late http.Request seen;
      final client = ApiClient(
        baseUrl: base,
        token: () => 'abc',
        httpClient: MockClient((r) async {
          seen = r;
          return jsonResponse({'ok': true}, 200);
        }),
      );
      await client.post('/api/v1/submissions', {'reason': 'سبب واضح'});
      expect(seen.method, 'POST');
      expect(seen.headers['Authorization'], 'Bearer abc');
      expect(seen.headers['Content-Type'], startsWith('application/json'));
      expect(jsonDecode(seen.body), {'reason': 'سبب واضح'});
    });

    test('sends no Authorization header when signed out', () async {
      late http.Request seen;
      final client = ApiClient(baseUrl: base, httpClient: MockClient((r) async {
        seen = r;
        return jsonResponse([], 200);
      }));
      await client.get('/api/v1/babs');
      expect(seen.headers.containsKey('Authorization'), isFalse);
    });
  });

  group('responses', () {
    test('decodes Arabic text as UTF-8', () async {
      final client = ApiClient(baseUrl: base, httpClient: MockClient((_) async => jsonResponse({'name': 'باب التوبة'}, 200)));
      expect((await client.get('/x') as Map)['name'], 'باب التوبة');
    });

    test('204 No Content returns null', () async {
      final client = ApiClient(baseUrl: base, httpClient: MockClient((_) async => http.Response('', 204)));
      await expectLater(client.delete('/api/v1/admin/clips/1'), completes);
    });

    test('problem+json becomes an ApiException with the detail and field errors', () async {
      final client = ApiClient(
        baseUrl: base,
        httpClient: MockClient((_) async => jsonResponse({
              'type': 'about:blank',
              'title': 'Bad Request',
              'status': 400,
              'detail': 'reason: Tell us in a sentence or two why this clip fits the bab',
              'errors': {'reason': 'Tell us in a sentence or two why this clip fits the bab'},
            }, 400, type: 'application/problem+json')),
      );
      final e = await _error(() => client.post('/api/v1/submissions', {}));
      expect(e.statusCode, 400);
      expect(e.message, startsWith('reason: '));
      expect(e.fieldErrors.keys, ['reason']);
    });

    test('falls back to the title, then to the status', () async {
      final body = <String, dynamic>{'title': 'Too Many Requests', 'status': 429};
      final client = ApiClient(baseUrl: base, httpClient: MockClient((_) async => jsonResponse(body, 429)));
      var e = await _error(() => client.post('/api/v1/submissions', {}));
      expect(e.isRateLimited, isTrue);
      expect(e.message, 'Too Many Requests');

      final plain = ApiClient(baseUrl: base, httpClient: MockClient((_) async => http.Response('oops', 502)));
      e = await _error(() => plain.get('/x'));
      expect(e.message, 'HTTP 502');
    });

    test('an error page that is not JSON keeps its status', () async {
      final client = ApiClient(baseUrl: base,
          httpClient: MockClient((_) async => http.Response('<html>Bad gateway</html>', 502)));
      final e = await _error(() => client.get('/x'));
      expect(e.statusCode, 502);
      expect(e.message, 'HTTP 502');
      expect(e.fieldErrors, isEmpty);
    });

    test('field error values that are not strings are still read', () async {
      final client = ApiClient(baseUrl: base, httpClient: MockClient((_) async => jsonResponse({
            'status': 400, 'detail': 'x', 'errors': {'startSec': 0, 'babIds': ['bad']},
          }, 400, type: 'application/problem+json')));
      final e = await _error(() => client.post('/x', {}));
      expect(e.fieldErrors, {'startSec': '0', 'babIds': '[bad]'});
    });

    test('an empty detail falls back to the title', () async {
      final client = ApiClient(baseUrl: base, httpClient: MockClient((_) async => jsonResponse({
            'status': 404, 'title': 'Not Found', 'detail': '',
          }, 404, type: 'application/problem+json')));
      final e = await _error(() => client.get('/x'));
      expect(e.isNotFound, isTrue);
      expect(e.message, 'Not Found');
    });

    test('each status has its own flag', () {
      ApiException e(int s) => ApiException(statusCode: s, message: '');
      expect(e(401).isUnauthorized, isTrue);
      expect(e(403).isForbidden, isTrue);
      expect(e(404).isNotFound, isTrue);
      expect(e(409).isConflict, isTrue);
      expect(e(429).isRateLimited, isTrue);
      expect(e(503).isUnavailable, isTrue);
      expect(const ApiException.network('down').isNetwork, isTrue);
      expect(e(500).isNetwork, isFalse);
    });

    test('a 401 on a call with a token tells the app to sign out; without a token it does not', () async {
      var signedOut = 0;
      String? token = 'old';
      final client = ApiClient(
        baseUrl: base,
        token: () => token,
        onUnauthorized: () => signedOut++,
        httpClient: MockClient((_) async => jsonResponse({'status': 401}, 401)),
      );
      await _error(() => client.get('/api/v1/me'));
      expect(signedOut, 1);
      token = null;
      await _error(() => client.get('/api/v1/me'));
      expect(signedOut, 1);
    });

    test('no connection becomes a network error (status 0)', () async {
      final client = ApiClient(
          baseUrl: base, httpClient: MockClient((_) async => throw http.ClientException('Connection refused')));
      final e = await _error(() => client.get('/api/v1/babs'));
      expect(e.isNetwork, isTrue);
      expect(e.statusCode, 0);
    });

    test('a slow server becomes a network error', () async {
      final client = ApiClient(
        baseUrl: base,
        timeout: const Duration(milliseconds: 50),
        httpClient: MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 500));
          return jsonResponse([], 200);
        }),
      );
      expect((await _error(() => client.get('/api/v1/babs'))).isNetwork, isTrue);
    });
  });

  group('SubulApi', () {
    test('pages through bab clips with the cursor the server returns', () async {
      final seen = <Uri>[];
      final api = SubulApi(ApiClient(
        baseUrl: base,
        httpClient: MockClient((r) async {
          seen.add(r.url);
          final last = r.url.queryParameters['cursor'] == 'NEXT';
          return jsonResponse({
            'bab': {'id': 1, 'slug': 'tawba', 'name': 'باب التوبة', 'description': null, 'clipCount': 2},
            'items': [_clipJson(last ? 2 : 1)],
            'nextCursor': last ? null : 'NEXT',
          }, 200);
        }),
      ));
      final first = await api.babClips('tawba', limit: 1);
      expect(first.hasMore, isTrue);
      final second = await api.babClips('tawba', cursor: first.nextCursor, limit: 1);
      expect(second.hasMore, isFalse);
      expect([...first.items, ...second.items].map((c) => c.id), [1, 2]);
      expect(seen.last.query, 'cursor=NEXT&limit=1');
    });

    test('suggest sends exactly the fields the backend expects', () async {
      late Map<String, dynamic> sent;
      final api = SubulApi(ApiClient(
        baseUrl: base,
        token: () => 't',
        httpClient: MockClient((r) async {
          sent = jsonDecode(r.body) as Map<String, dynamic>;
          return jsonResponse(_mySubmissionJson(), 200);
        }),
      ));
      final s = await api.suggest(
          url: 'https://youtu.be/abc?t=90', babId: 3, reason: 'سبب كافٍ لهذا الباب');
      // No length: the server computes it.
      expect(sent.keys.toSet(), {'url', 'audioUrl', 'babId', 'reason', 'title', 'startSec', 'endSec'});
      expect(s.startSec, 90);
    });
  });
}

Future<ApiException> _error(Future<Object?> Function() call) async {
  try {
    await call();
  } on ApiException catch (e) {
    return e;
  }
  fail('expected an ApiException');
}

Map<String, dynamic> _clipJson(int id) => {
      'id': id,
      'title': 'Clip $id',
      'summary': null,
      'startSec': 90,
      'endSec': null,
      'openUrl': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=90s',
      'video': {
        'id': 7,
        'platform': 'youtube',
        'title': null,
        'channelTitle': null,
        'durationSec': null,
        'thumbnailUrl': null,
      },
      'source': null,
    };

Map<String, dynamic> _mySubmissionJson() => {
      'id': 5,
      'url': 'https://youtu.be/abc?t=90',
      'babId': 3,
      'babName': 'باب الصبر',
      'startSec': 90,
      'endSec': null,
      'reason': 'سبب كافٍ لهذا الباب',
      'status': 'pending',
      'createdAt': '2026-12-02T18:30:00.123456Z',
      'expiresAt': '2026-12-09T18:30:00.123456Z',
      'reviewNote': null,
      'clipId': null,
    };
