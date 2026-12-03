/// One page of a cursor-paginated list. Pass [nextCursor] back to get the next page.
class Paged<T> {
  const Paged({required this.items, this.nextCursor});

  final List<T> items;

  /// Null on the last page.
  final String? nextCursor;

  bool get hasMore => nextCursor != null;

  factory Paged.fromJson(Map<String, dynamic> json, T Function(Map<String, dynamic>) item) => Paged(
        items: (json['items'] as List).map((e) => item(e as Map<String, dynamic>)).toList(),
        nextCursor: json['nextCursor'] as String?,
      );
}
