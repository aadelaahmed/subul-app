/// An error from the Subul backend, read from its RFC 9457 problem+json body.
///
/// [statusCode] is 0 when the server was never reached (offline, DNS, timeout).
class ApiException implements Exception {
  const ApiException({
    required this.statusCode,
    required this.message,
    this.fieldErrors = const {},
  });

  /// No response at all: show "check your connection", not the server's words.
  const ApiException.network(String detail)
      : this(statusCode: 0, message: detail);

  final int statusCode;

  /// The server's `detail` (or `title`), ready to show the user.
  final String message;

  /// For a 400 from validation: field name -> message, e.g. {'reason': 'Tell us ...'}.
  final Map<String, String> fieldErrors;

  bool get isNetwork => statusCode == 0;
  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isConflict => statusCode == 409;

  /// A limit was reached: the daily suggestions, or too many sign-ins from one network address.
  bool get isRateLimited => statusCode == 429;

  /// Sign-in with this provider is not configured on the server.
  bool get isUnavailable => statusCode == 503;

  /// Builds the exception from a problem+json body (already decoded), or falls back to the status.
  factory ApiException.fromResponse(int statusCode, Object? body) {
    if (body is Map<String, dynamic>) {
      final detail = body['detail'] as String?;
      final title = body['title'] as String?;
      final rawErrors = body['errors'];
      final errors = <String, String>{};
      if (rawErrors is Map) {
        rawErrors.forEach((key, value) => errors['$key'] = '$value');
      }
      return ApiException(
        statusCode: statusCode,
        message: (detail != null && detail.isNotEmpty) ? detail : (title ?? 'HTTP $statusCode'),
        fieldErrors: errors,
      );
    }
    return ApiException(statusCode: statusCode, message: 'HTTP $statusCode');
  }

  @override
  String toString() => 'ApiException($statusCode): $message';
}
