import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/link_icon.dart';
import '../../common/widgets.dart';
import '../../models/models.dart';
import '../suggest/suggest_screen.dart';
import '../account/sign_in_view.dart';
import 'open_suggested_clip.dart';

/// "اقتراحاتي": the signed-in user's suggestions, newest first, with what happened to each.
class MySuggestionsScreen extends StatelessWidget {
  const MySuggestionsScreen({super.key, this.opened});

  /// Fires when the tab is opened; the list then reloads. The tab is kept alive behind the others, so without
  /// it a suggestion sent after signing in would not show until a pull to refresh.
  final Listenable? opened;

  @override
  Widget build(BuildContext context) {
    final session = AppScope.of(context).session;
    return LitBody(
      child: ListenableBuilder(
        listenable: session,
        builder: (context, _) => session.isSignedIn
            // Keyed by user, so signing in as someone else starts a fresh list.
            ? _MySuggestionsList(key: ValueKey(session.user?.id), opened: opened)
            : const SignInView(reason: 'سجّل الدخول لترى اقتراحاتك وما حدث لكل واحد منها.'),
      ),
    );
  }
}

class _MySuggestionsList extends StatefulWidget {
  const _MySuggestionsList({super.key, this.opened});

  final Listenable? opened;

  @override
  State<_MySuggestionsList> createState() => _MySuggestionsListState();
}

class _MySuggestionsListState extends State<_MySuggestionsList> {
  final List<MySubmission> _items = [];
  String? _cursor;
  bool _loading = false;
  bool _done = false;
  Object? _error;

  /// The suggestion whose clip is being looked up (a tap on an accepted one), so a second tap waits.
  int? _opening;

  @override
  void initState() {
    super.initState();
    widget.opened?.addListener(_onOpened);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMore());
  }

  @override
  void didUpdateWidget(_MySuggestionsList old) {
    super.didUpdateWidget(old);
    if (!identical(old.opened, widget.opened)) {
      old.opened?.removeListener(_onOpened);
      widget.opened?.addListener(_onOpened);
    }
  }

  @override
  void dispose() {
    widget.opened?.removeListener(_onOpened);
    super.dispose();
  }

  void _onOpened() {
    if (mounted && !_loading) _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _items.clear();
      _cursor = null;
      _done = false;
    });
    await _loadMore();
  }

  Future<void> _open(MySubmission item) async {
    if (_opening != null) return;
    setState(() => _opening = item.id);
    try {
      await openSuggestedClip(context, item);
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  /// Changes a suggestion still waiting for review (doc 39), then shows the list as it is now.
  Future<void> _edit(MySubmission item) async {
    final saved = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => SuggestScreen(editing: item)));
    if (saved == true && mounted) _refresh();
  }

  Future<void> _loadMore() async {
    if (_loading || _done || !mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await AppScope.of(context).api.mySuggestions(cursor: _cursor);
      if (!mounted) return;
      setState(() {
        _items.addAll(page.items);
        _cursor = page.nextCursor;
        _done = !page.hasMore;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        itemCount: _items.length + 2,
        separatorBuilder: (context, index) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          if (i == 0) {
            return const PageHeader(
              title: 'اقتراحاتي',
              subtitle: 'كل اقتراح ينتظر المراجعة أسبوعًا. إذا قُبل يظهر في الباب للجميع.',
              back: false,
              padding: EdgeInsets.fromLTRB(0, 18, 0, 6),
            );
          }
          final index = i - 1;
          if (index < _items.length) {
            final item = _items[index];
            return SuggestionCard(
              item: item,
              onOpen: item.opensClip ? () => _open(item) : null,
              opening: _opening == item.id,
              onEdit: item.canEdit(DateTime.now()) ? () => _edit(item) : null,
            );
          }
          if (_error != null) return ErrorView(error: _error!, onRetry: _loadMore);
          if (_done) {
            return _items.isEmpty
                ? const EmptyView(message: 'لم ترسل اقتراحات بعد. افتح بابًا واقترح مقطعًا نفعك.')
                : const SizedBox.shrink();
          }
          WidgetsBinding.instance.addPostFrameCallback((_) => _loadMore());
          return const LoadingView();
        },
      ),
    );
  }
}

class SuggestionCard extends StatelessWidget {
  const SuggestionCard({super.key, required this.item, this.onOpen, this.opening = false, this.onEdit});

  final MySubmission item;

  /// «عدّل الاقتراح», while it waits for review (doc 39); null: no button.
  final VoidCallback? onEdit;

  static const editLabel = 'عدّل الاقتراح';
  static const clipGoneNote = 'قُبل، ثم حذف المشرف المقطع: لم يعد متاحًا.';

  /// Opens the clip an accepted suggestion became (NEXT-TASKS N9); null: the card is not tappable.
  final VoidCallback? onOpen;

  /// The clip is being looked up: a small spinner in place of the arrow.
  final bool opening;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (label, bg, fg) = switch (item.status) {
      SubmissionStatus.pending => ('قيد المراجعة', c.pendingBg, c.pendingFg),
      SubmissionStatus.accepted => ('قُبل', c.acceptedBg, c.acceptedFg),
      SubmissionStatus.rejected => ('لم يُقبل', c.rejectedBg, c.rejectedFg),
      SubmissionStatus.expired => ('انتهت المهلة', c.expiredBg, c.expiredFg),
      SubmissionStatus.unknown => ('—', c.expiredBg, c.expiredFg),
    };
    final (note, noteColor) = switch (item.status) {
      SubmissionStatus.pending => ('تنتهي المهلة ${daysLeftLabel(item.expiresAt)}', c.pendingFg),
      SubmissionStatus.accepted => item.clipGone
          ? (clipGoneNote, c.muted)
          : (onOpen == null ? 'أُضيف إلى الباب' : 'أُضيف إلى الباب. اضغط لتشاهده.', c.acceptedFg),
      SubmissionStatus.rejected =>
        (item.reviewNote == null ? 'لم يُقبل هذه المرة' : 'ملاحظة المشرف: ${item.reviewNote}', c.rejectedFg),
      SubmissionStatus.expired => ('لم يُراجع خلال أسبوع، يمكنك إرساله مرة أخرى', c.muted),
      SubmissionStatus.unknown => ('', c.muted),
    };
    final noteStyle = TextStyle(fontSize: 14, fontWeight: FontWeight.w700, height: 1.6, color: noteColor);
    final body = Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // The status goes under a long bab name instead of squeezing it (large text overflowed).
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(item.babName,
                  style: TextStyle(
                      fontFamily: kDisplayFont, fontSize: 19, fontWeight: FontWeight.w800, height: 1.5, color: c.ink)),
              Pill(text: label, background: bg, foreground: fg),
            ],
          ),
          const SizedBox(height: 10),
          Row(children: [
            if (item.isPlaylist)
              ...[const PlaylistTag(), const SizedBox(width: 8)]
            else if (item.length != null)
              ...[LengthTag(length: item.length!), const SizedBox(width: 8)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (url, kind) in [(item.url, LinkKind.video), (item.audioUrl, LinkKind.audio)])
                  if (url != null) LinkLine(url: url, kind: kind, style: TextStyle(fontSize: 13.5, color: c.muted)),
              ]),
            ),
          ]),
          if (item.title != null) ...[
            const SizedBox(height: 10),
            Text(item.title!, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.6, color: c.ink)),
          ],
          if (item.reason != null) ...[
            const SizedBox(height: 10),
            Text(item.reason!, style: TextStyle(fontSize: 16, height: 1.7, color: c.body)),
          ],
          if (note.isNotEmpty) ...[
            const SizedBox(height: 10),
            if (onOpen == null)
              Text(note, style: noteStyle)
            else
              // An accepted suggestion opens its clip: the line says so, with the arrow (or a spinner while it loads).
              Row(children: [
                Expanded(child: Text(note, style: noteStyle)),
                const SizedBox(width: 8),
                if (opening)
                  SizedBox.square(
                      dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: noteColor))
                else
                  Icon(Icons.chevron_right, color: noteColor), // mirrors in RTL: points forward, to the left
              ]),
          ],
          if (item.editedAt != null && item.status == SubmissionStatus.pending) ...[
            const SizedBox(height: 4),
            Text('عدّلته بعد إرساله', style: TextStyle(fontSize: 13, color: c.muted)),
          ],
          if (onEdit != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined),
                label: const Text(editLabel),
              ),
            ),
          ],
        ]),
      );
    if (onOpen == null) return Card(child: body);
    return Card(
      child: InkWell(
        onTap: opening ? null : onOpen,
        customBorder: Theme.of(context).cardTheme.shape,
        child: body,
      ),
    );
  }
}
