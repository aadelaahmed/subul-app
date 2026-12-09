import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/widgets.dart';
import '../../models/models.dart';
import 'review_item_screen.dart';

/// Admin: the suggestions in one status, newest first, one row each with the link's picture (doc 39). A row opens the
/// suggestion's review page ([ReviewItemScreen]), where it is accepted or rejected: no decision from the list.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key});

  static const statuses = {'pending': 'قيد المراجعة', 'accepted': 'مقبولة', 'rejected': 'مرفوضة', 'expired': 'انتهت'};

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  String _status = 'pending';
  Future<List<ReviewRow>>? _rows;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _rows ??= AppScope.of(context).admin.reviewList(status: _status);
  }

  void _load([String? status]) {
    setState(() {
      _status = status ?? _status;
      _rows = AppScope.of(context).admin.reviewList(status: _status);
    });
  }

  Future<void> _open(ReviewRow row) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => ReviewItemScreen(submissionId: row.submission.id)));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    // The title and the status chips scroll with the suggestions (a fixed header left a small phone at large text no
    // room for the list).
    final top = [
      const PageHeader(title: 'مراجعة الاقتراحات', back: true, padding: EdgeInsets.fromLTRB(0, 12, 0, 4)),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            for (final e in ReviewScreen.statuses.entries)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width - 40),
                  child: ChoiceChip(
                    label: Text(e.value, maxLines: 2, softWrap: true),
                    selected: _status == e.key,
                    onSelected: (_) => _load(e.key),
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 4),
    ];
    const padding = EdgeInsets.fromLTRB(20, 0, 20, 24);
    return Scaffold(
      body: LitBody(
        child: FutureBuilder<List<ReviewRow>>(
          future: _rows,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return ListView(padding: padding, children: [...top, const LoadingView()]);
            }
            if (snap.hasError) {
              return ListView(
                padding: padding,
                children: [
                  ...top,
                  ErrorView(error: snap.error!, onRetry: _load),
                ],
              );
            }
            final rows = snap.data!;
            return RefreshIndicator(
              onRefresh: () async => _load(),
              child: ListView.builder(
                padding: padding,
                itemCount: top.length + (rows.isEmpty ? 1 : rows.length),
                itemBuilder: (context, i) {
                  if (i < top.length) return top[i];
                  if (rows.isEmpty) return const EmptyView(message: 'لا توجد اقتراحات هنا.', icon: Icons.task_alt);
                  final row = rows[i - top.length];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: ReviewRowCard(row: row, pending: _status == 'pending', onTap: () => _open(row)),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

/// One suggestion in the list: the link's picture, who sent it for which bab, the times and the length, how many sent
/// the same link, when it was changed or runs out, and the start of the reason. Tapping opens it.
class ReviewRowCard extends StatelessWidget {
  const ReviewRowCard({super.key, required this.row, required this.pending, required this.onTap});

  final ReviewRow row;
  final bool pending;
  final VoidCallback onTap;

  /// «34:00 – 41:00», «من 34:00» or «من البداية».
  static String times(Submission s) => switch ((s.startSec, s.endSec)) {
    (null, _) => 'من البداية',
    (final from?, null) => 'من ${clock(from)}',
    (final from?, final to?) => '${clock(from)} – ${clock(to)}',
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = row.submission;
    return Semantics(
      button: true,
      child: Card(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                VideoThumb(url: row.picture, width: 104, height: 78, radius: 12),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.babName.isEmpty ? 'باب محذوف' : s.babName,
                        style: TextStyle(
                          fontFamily: kDisplayFont,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: colors.ink,
                        ),
                      ),
                      Text('${s.userName} · ${times(s)}', style: TextStyle(fontSize: 13.5, color: colors.muted)),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (s.isPlaylist) const PlaylistTag() else if (s.length != null) LengthTag(length: s.length!),
                          if (row.sameLinkCount > 1)
                            Pill(
                              text: 'اقتُرح ${row.sameLinkCount} مرات',
                              background: colors.chip,
                              foreground: colors.ink,
                            ),
                          if (s.editedAt != null)
                            Pill(text: 'عدّله صاحبه', background: colors.pendingBg, foreground: colors.pendingFg),
                        ],
                      ),
                      if (s.title != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          s.title!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, height: 1.5, color: colors.ink),
                        ),
                      ],
                      if (s.reason != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          s.reason!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14.5, height: 1.6, color: colors.body),
                        ),
                      ],
                      if (pending) ...[
                        const SizedBox(height: 4),
                        Text(
                          'ينتهي ${daysLeftLabel(s.expiresAt)}',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: colors.warning),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: colors.muted), // mirrors in RTL: points forward, to the left
              ],
            ),
          ),
        ),
      ),
    );
  }
}
