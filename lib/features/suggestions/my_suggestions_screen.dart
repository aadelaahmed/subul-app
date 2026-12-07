import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/link_icon.dart';
import '../../common/widgets.dart';
import '../../models/models.dart';
import '../account/sign_in_view.dart';

/// "اقتراحاتي": the signed-in user's suggestions, newest first, with what happened to each.
class MySuggestionsScreen extends StatelessWidget {
  const MySuggestionsScreen({super.key, this.opened});

  /// Fires when the tab is opened; the list then reloads. The tab is kept alive behind the others, so without
  /// it a suggestion sent after signing in would not show until a pull to refresh.
  final Listenable? opened;

  @override
  Widget build(BuildContext context) {
    final session = AppScope.of(context).session;
    return SafeArea(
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
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        itemCount: _items.length + 2,
        separatorBuilder: (context, index) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          if (i == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(4, 24, 4, 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('اقتراحاتي', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text('كل اقتراح ينتظر المراجعة أسبوعًا. إذا قُبل يظهر في الباب للجميع.',
                    style: TextStyle(fontSize: 13.5, color: context.colors.muted, height: 1.6)),
              ]),
            );
          }
          final index = i - 1;
          if (index < _items.length) return SuggestionCard(item: _items[index]);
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
  const SuggestionCard({super.key, required this.item});

  final MySubmission item;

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
      SubmissionStatus.pending => ('تنتهي المهلة ${daysLeftLabel(item.expiresAt)}', c.muted),
      SubmissionStatus.accepted => ('أُضيف إلى الباب', c.acceptedFg),
      SubmissionStatus.rejected =>
        (item.reviewNote == null ? 'لم يُقبل هذه المرة' : 'ملاحظة المشرف: ${item.reviewNote}', c.rejectedFg),
      SubmissionStatus.expired => ('لم يُراجع خلال أسبوع، يمكنك إرساله مرة أخرى', c.muted),
      SubmissionStatus.unknown => ('', c.muted),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // The status goes under a long bab name instead of squeezing it (large text overflowed).
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(item.babName,
                  style: const TextStyle(fontFamily: kDisplayFont, fontSize: 18, fontWeight: FontWeight.w700)),
              Pill(text: label, background: bg, foreground: fg),
            ],
          ),
          const SizedBox(height: 6),
          Row(children: [
            if (item.length != null) ...[LengthTag(length: item.length!), const SizedBox(width: 8)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (url, kind) in [(item.url, LinkKind.video), (item.audioUrl, LinkKind.audio)])
                  if (url != null) LinkLine(url: url, kind: kind, style: TextStyle(fontSize: 12.5, color: c.muted)),
              ]),
            ),
          ]),
          if (item.reason != null) ...[
            const SizedBox(height: 6),
            Text(item.reason!, style: TextStyle(fontSize: 14, height: 1.65, color: c.body)),
          ],
          if (note.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(note, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: noteColor)),
          ],
        ]),
      ),
    );
  }
}
