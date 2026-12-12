import 'package:material_ui/material_ui.dart';

import '../common/messages.dart';
import '../core/api_exception.dart';
import '../features/abwab/abwab_screen.dart';
import '../features/account/account_screen.dart';
import '../features/admin/pending_reviews.dart';
import '../features/admin/review_item_screen.dart';
import '../features/clip/clip_screen.dart';
import '../features/suggest/suggest_screen.dart';
import '../features/suggestions/my_suggestions_screen.dart';
import '../models/models.dart';
import '../notifications/push.dart';
import '../notifications/reminders.dart';
import 'app_scope.dart';
import 'theme.dart';

/// The three tabs of the design: الأبواب · اقتراحاتي · حسابي. Each tab keeps its place when you switch.
///
/// Also opens what a tapped reminder asks for, and keeps the admin's "waiting for review" badge fresh
/// (on start, when the app comes back to the front, and when the account tab opens).
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _tab = 0;
  Reminders? _reminders;
  PendingReviews? _pending;
  /// Fired each time «اقتراحاتي» is opened, so it shows a suggestion sent a moment ago and any decision since.
  final _mineOpened = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = AppScope.of(context);
    if (!identical(_reminders, scope.reminders)) {
      _reminders?.tapped.removeListener(_onReminderTapped);
      _reminders = scope.reminders;
      _reminders?.tapped.addListener(_onReminderTapped);
      // The app may have been started by a tap, before this screen existed.
      WidgetsBinding.instance.addPostFrameCallback((_) => _onReminderTapped());
    }
    _pending = scope.pendingReviews;
    WidgetsBinding.instance.addPostFrameCallback((_) => _pending?.refresh());
  }

  @override
  void dispose() {
    _reminders?.tapped.removeListener(_onReminderTapped);
    _mineOpened.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _pending?.refresh();
      _reminders?.resumed();
    }
  }

  void _onReminderTapped() {
    final payload = _reminders?.tapped.value;
    if (payload == null || !mounted) return;
    _reminders!.tapped.value = null;
    if (ReminderPayload.isDaily(payload)) {
      _openDailyClip(ReminderPayload.kindOf(payload), bab: ReminderPayload.babOf(payload));
    } else if (payload == ReminderPayload.suggest) {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SuggestScreen()));
    } else if (AccountPayload.acceptedClip(payload) case final clipId?) {
      openBroadcastClip(context, clipId, crumb: acceptedClipCrumb); // the clip of the user's accepted suggestion (N19)
    } else if (AccountPayload.reviewSubmission(payload) case final submissionId?) {
      if (AppScope.of(context).session.isAdmin) {
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ReviewItemScreen(submissionId: submissionId)));
      }
    } else if (BroadcastPayload.isBroadcast(payload)) {
      final clipId = BroadcastPayload.clipIdOf(payload);
      if (clipId != null) openBroadcastClip(context, clipId);
      // Without a clip the tap just opened the app: the home screen shows the message.
    }
  }

  /// The next clip of the reminder's bab, in order, one per reminder, however many clips the bab has.
  /// The bab is the one the notification named ([bab], a different one each day, N21), else the
  /// server's bab, else one picked now. A reminder for a [kind] (short most days, medium mid-week, long
  /// on Friday) opens the next clip of that kind; when the bab has none of it, the next clip of any kind.
  Future<void> _openDailyClip(ClipLength? kind, {String? bab}) async {
    final scope = AppScope.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final reminders = scope.reminders;
    if (reminders == null) return;
    final slug = bab ?? await reminders.babForTap(kind);
    if (slug == null) {
      messenger.showSnackBar(const SnackBar(content: Text('لا مقاطع في الأبواب بعد.')));
      return;
    }
    // Each bab keeps its own place; the server's one bab keeps the place it always had.
    final place = reminders.config.randomBab ? slug : null;
    var length = kind;
    Future<BabClips> page(String? cursor) => scope.api.babClips(slug, length: length, cursor: cursor, limit: 100);
    try {
      var pick = await reminders.nextDailyClip(page, kind: kind, bab: place);
      if (pick == null && kind != null) {
        length = null;
        pick = await reminders.nextDailyClip(page, bab: place);
      }
      final found = pick;
      if (found == null) {
        messenger.showSnackBar(const SnackBar(content: Text('لا مقاطع في باب اليوم بعد.')));
        return;
      }
      var cursor = found.nextCursor;
      navigator.push(MaterialPageRoute<void>(
        builder: (_) => ClipScreen(
          bab: found.bab,
          clips: found.clips,
          index: found.index,
          // "Next" past what was read goes on into the bab's following pages.
          loadMore: cursor == null
              ? null
              : () async {
                  final at = cursor;
                  if (at == null) return;
                  final more = await page(at);
                  found.clips.addAll(more.items);
                  cursor = more.nextCursor;
                },
        ),
      ));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text(e.isNotFound ? 'باب مقطع اليوم غير متاح الآن.' : errorMessage(e)),
      ));
    }
  }

  void _select(int tab) {
    setState(() => _tab = tab);
    if (tab == 1) _mineOpened.value++;
    if (tab == 2) _pending?.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final pending = AppScope.of(context).pendingReviews;
    return Scaffold(
      body: IndexedStack(index: _tab, children: [
        AbwabScreen(onAccount: () => _select(2)),
        MySuggestionsScreen(opened: _mineOpened),
        const AccountScreen(),
      ]),
      bottomNavigationBar: ListenableBuilder(
        listenable: pending ?? const _Never(),
        builder: (context, _) {
          final count = pending?.count ?? 0;
          return _LampTabs(selected: _tab, onSelected: _select, tabs: [
            (Icons.home_outlined, 'الأبواب', 0),
            (Icons.list_alt_outlined, 'اقتراحاتي', 0),
            (Icons.person_outline, 'حسابي', count),
          ]);
        },
      ),
    );
  }
}

/// The tab bar of design 9 «السراج»: the open tab's icon and label in amber, with a short glowing amber line above
/// it. Labels stop growing at 130% text, like Material's bar, so three tabs always fit on the smallest phone.
class _LampTabs extends StatelessWidget {
  const _LampTabs({required this.selected, required this.onSelected, required this.tabs});

  final int selected;
  final ValueChanged<int> onSelected;

  /// Icon, label and badge count (0: no badge).
  final List<(IconData, String, int)> tabs;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: DecoratedBox(
        decoration: BoxDecoration(color: colors.navBar, border: Border(top: BorderSide(color: colors.line))),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
            child: Row(children: [
              for (final (i, (icon, label, badge)) in tabs.indexed)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == selected,
                    child: InkWell(
                      onTap: () => onSelected(i),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 64),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Container(
                            width: 30,
                            height: 3,
                            decoration: BoxDecoration(
                              color: i == selected ? colors.accent : Colors.transparent,
                              borderRadius: BorderRadius.circular(3),
                              boxShadow: i == selected ? [BoxShadow(color: colors.accent, blurRadius: 12)] : null,
                            ),
                          ),
                          const SizedBox(height: 9),
                          Badge.count(
                            count: badge,
                            isLabelVisible: badge > 0,
                            child: Icon(icon, color: i == selected ? colors.primary : colors.muted),
                          ),
                          const SizedBox(height: 3),
                          Text(label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: i == selected ? FontWeight.w800 : FontWeight.w500,
                                color: i == selected ? colors.primary : colors.muted,
                              )),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A Listenable that never fires, for when there is no badge to watch.
class _Never implements Listenable {
  const _Never();

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}

/// The crumb over a clip opened from a broadcast (N18).
const broadcastClipCrumb = 'تنبيه من سُبُل';

/// The crumb over the clip of an accepted suggestion, opened from its notification (N19).
const acceptedClipCrumb = 'من اقتراحاتك';

/// Opens the clip a broadcast points to, on its own (N18). Hidden or deleted since: says so.
Future<void> openBroadcastClip(BuildContext context, int clipId, {String crumb = broadcastClipCrumb}) async {
  final api = AppScope.of(context).api;
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    final clip = await api.clip(clipId);
    navigator.push(MaterialPageRoute<void>(
      builder: (_) => ClipScreen(
        bab: const Bab(id: 0, slug: '', name: 'سُبُل', clipCount: 1),
        clips: [clip],
        index: 0,
        total: 1,
        crumb: crumb,
      ),
    ));
  } on ApiException catch (e) {
    messenger.showSnackBar(SnackBar(
      content: Text(e.isNotFound ? 'لم يعد هذا المقطع متاحًا.' : errorMessage(e)),
    ));
  }
}
