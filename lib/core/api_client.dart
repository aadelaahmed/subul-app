import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_exception.dart';

/// Returns the current access token, or null when signed out.
typedef TokenReader = String? Function();

/// Thin JSON-over-HTTP client for the Subul backend.
///
/// * Sends the bearer token on every call when there is one. The server ignores it on public reads,
///   so a stale token never breaks the home screen.
/// * Decodes bodies as UTF-8 (Arabic text), and turns every non-2xx answer into an [ApiException].
/// * Calls [onUnauthorized] on a 401 from a call that sent a token, so the app can sign the user out.
class ApiClient {
  ApiClient({
    required Uri baseUrl,
    http.Client? httpClient,
    TokenReader? token,
    this.onUnauthorized,
    this.timeout = const Duration(seconds: 20),
  })  : _base = _withoutTrailingSlash(baseUrl),
        _http = httpClient ?? http.Client(),
        _token = token ?? _noToken;

  final Uri _base;
  final http.Client _http;
  final TokenReader _token;
  final void Function()? onUnauthorized;
  final Duration timeout;

  static String? _noToken() => null;

  Future<dynamic> get(String path, {Map<String, Object?>? query}) => _send('GET', path, query: query);

  Future<dynamic> post(String path, [Object? body]) => _send('POST', path, body: body);

  Future<dynamic> put(String path, Object? body) => _send('PUT', path, body: body);

  Future<void> delete(String path) => _send('DELETE', path);

  /// Builds the full URL. Null query values are left out.
  Uri uri(String path, [Map<String, Object?>? query]) {
    final params = <String, String>{
      for (final e in (query ?? const <String, Object?>{}).entries)
        if (e.value != null) e.key: '${e.value}',
    };
    return _base.replace(
      path: '${_base.path}$path',
      queryParameters: params.isEmpty ? null : params,
    );
  }

  Future<dynamic> _send(String method, String path, {Map<String, Object?>? query, Object? body}) async {
    final request = http.Request(method, uri(path, query));
    request.headers['Accept'] = 'application/json, application/problem+json';
    final token = _token();
    if (token != null) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await http.Response.fromStream(await _http.send(request).timeout(timeout));
    } on TimeoutException {
      throw const ApiException.network('The server took too long to answer.');
    } on http.ClientException catch (e) {
      throw ApiException.network(e.message);
    }

    final text = utf8.decode(response.bodyBytes);
    final Object? json = text.isEmpty ? null : _tryDecode(text);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return json;
    }
    if (response.statusCode == 401 && token != null) {
      onUnauthorized?.call();
    }
    throw ApiException.fromResponse(response.statusCode, json);
  }

  static Object? _tryDecode(String text) {
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }

  static Uri _withoutTrailingSlash(Uri uri) =>
      uri.path.endsWith('/') ? uri.replace(path: uri.path.substring(0, uri.path.length - 1)) : uri;

  void close() => _http.close();
}
