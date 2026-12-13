import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/messages.dart';
import '../../common/widgets.dart';
import '../../models/models.dart';
import 'admin_bab_screen.dart';
import 'broadcast_screen.dart';
import 'admin_search_screen.dart';
import 'admin_babs_screen.dart';
import 'import/import_screen.dart';
import 'review_screen.dart';
import 'sources_screen.dart';

/// The admin's dashboard: totals, every bab with its items, and the actions to add abwab and items.
/// Wide screens (a laptop browser, a tablet) show the abwab and the selected bab's items side by side;
/// phones open a bab on its own screen.
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  /// From this width the dashboard shows two panes.
  static const wideFrom = 900.0;

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  List<AdminBab>? _babs;
  int? _pending;
  Object? _error;
  int? _selectedId;

  /// The abwab ticked for deleting together (doc 39); null: not choosing.
  Set<int>? _chosen;

  /// Deletes the ticked abwab, each with the clips only in it, after the server says how many clips go (doc 39).
  Future<void> _deleteChosen() async {
    final chosen = _chosen;
    if (chosen == null || chosen.isEmpty) return;
    final admin = AppScope.of(context).admin;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final going = await admin.deleteBabs(chosen.toList(), dryRun: true);
      if (!mounted) return;
      final sure = await confirmDelete(
        context,
        title: chosen.length == 1 ? 'حذف باب واحد؟' : 'حذف ${chosen.length} أبواب؟',
        body: deleteBabsBody(going).replaceFirst('معه', chosen.length == 1 ? 'معه' : 'معها'),
      );
      if (!sure || !mounted) return;
      final done = await admin.deleteBabs(chosen.toList());
      messenger.showSnackBar(SnackBar(content: Text(done.babs == 1 ? 'حُذف باب واحد' : 'حُذفت ${done.babs} أبواب')));
      setState(() => _chosen = null);
      await _load();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final admin = AppScope.of(context).admin;
    setState(() => _error = null);
    try {
      final babs = await admin.babs();
      int? pending;
      try {
        pending = (await admin.reviewQueue()).fold<int>(0, (sum, g) => sum + g.count);
      } catch (_) {
        pending = null; // the totals still show without it
      }
      if (!mounted) return;
      setState(() {
        _babs = babs;
        _pending = pending;
        if (_selectedId == null || babs.every((b) => b.id != _selectedId)) {
          _selectedId = babs.isEmpty ? null : babs.first.id;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _createBab() async {
    final admin = AppScope.of(context).admin;
    final messenger = ScaffoldMessenger.of(context);
    AdminBab? created;
    // The dialog saves itself and stays open on errors (e.g. a slug already in use).
    await showDialog<BabForm>(
      context: context,
      builder: (_) => BabFormDialog(
        onSave: (form) async {
          created = await admin.createBab(
            slug: form.slug,
            name: form.name,
            description: form.description,
            sortOrder: form.sortOrder,
            published: form.published,
          );
        },
      ),
    );
    final bab = created;
    if (bab == null || !mounted) return;
    messenger.showSnackBar(SnackBar(content: Text('أُضيف ${bab.name}')));
    _selectedId = bab.id;
    await _load();
  }

  void _replace(AdminBab bab) {
    final babs = _babs;
    if (babs == null) return;
    setState(() => _babs = [for (final b in babs) b.id == bab.id ? bab : b]);
  }

  Future<void> _openOnPhone(AdminBab bab) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AdminBabScreen(bab: bab)));
    if (mounted) await _load();
  }

  Future<void> _openReview() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ReviewScreen()));
    if (mounted) await _load();
  }

  Future<void> _openImport() async {
    final added = await Navigator.of(context).push<int>(MaterialPageRoute(builder: (_) => const ImportScreen()));
    if ((added ?? 0) > 0 && mounted) await _load();
  }

  void _openSources() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SourcesScreen()));

  void _openBroadcast() =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BroadcastScreen()));

  /// The admin's search (NEXT-TASKS N8); what was found may have been changed there, so the list reloads.
  Future<void> _openSearch() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AdminSearchScreen()));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final babs = _babs;
    const title = PageHeader(title: 'لوحة التحكم', inline: true, padding: EdgeInsets.fromLTRB(0, 12, 0, 8));
    return Scaffold(
      body: LitBody(
        child: _error != null
            ? ListView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  title,
                  ErrorView(error: _error!, onRetry: _load),
                ],
              )
            : babs == null
            ? ListView(padding: const EdgeInsets.symmetric(horizontal: 20), children: const [title, LoadingView()])
            : LayoutBuilder(
                builder: (context, size) {
                  // Side by side needs height too: with a keyboard up (a dialog open) or very large text on
                  // a landscape screen, the one-list phone layout is used instead.
                  final wide = size.maxWidth >= AdminDashboardScreen.wideFrom && size.maxHeight >= 420;
                  final header = _Totals(
                    babs: babs,
                    pending: _pending,
                    onSearch: _openSearch,
                    onReview: _openReview,
                    onImport: _openImport,
                    onSources: _openSources,
                    onBroadcast: _openBroadcast,
                    onRefresh: _load,
                    onCreate: _createBab,
                    wide: wide,
                  );
                  final chosen = _chosen;
                  final list = _BabList(
                    babs: babs,
                    selectedId: wide ? _selectedId : null,
                    chosen: chosen,
                    onTap: (b) => chosen != null
                        ? setState(() => chosen.contains(b.id) ? chosen.remove(b.id) : chosen.add(b.id))
                        : wide
                        ? setState(() => _selectedId = b.id)
                        : _openOnPhone(b),
                    // The title and totals scroll with the abwab (beside the open bab on wide screens): at large
                    // text they are tall enough to leave the list no room.
                    header: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        title,
                        header,
                        if (babs.isNotEmpty)
                          SelectionBar(
                            chosen: chosen?.length,
                            total: babs.length,
                            what: 'الأبواب',
                            onStart: () => setState(() => _chosen = {}),
                            onAll: () => setState(() => _chosen = {for (final b in babs) b.id}),
                            onCancel: () => setState(() => _chosen = null),
                            onDelete: _deleteChosen,
                          ),
                      ],
                    ),
                  );
                  if (!wide) return list;
                  final selected = babs.where((b) => b.id == _selectedId).firstOrNull;
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(width: 380, child: list),
                      VerticalDivider(width: 1, color: context.colors.line),
                      Expanded(
                        child: selected == null
                            // Scrolls when the pane is short (landscape, large text, a keyboard up for a dialog).
                            ? const SingleChildScrollView(child: EmptyView(message: 'اختر بابًا لترى مقاطعه.'))
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                                    child: Text(
                                      selected.name,
                                      style: const TextStyle(
                                        fontFamily: kDisplayFont,
                                        fontSize: 24,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: AdminBabView(
                                      key: ValueKey(selected.id),
                                      bab: selected,
                                      onChanged: _replace,
                                      onDeleted: () {
                                        _selectedId = null;
                                        _load();
                                      },
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }
}

/// What the admin checks first: the suggestions waiting (lit when there are some), two totals, the tools,
/// and the heading of the abwab with "باب جديد".
class _Totals extends StatelessWidget {
  const _Totals({
    required this.babs,
    required this.pending,
    required this.onSearch,
    required this.onReview,
    required this.onImport,
    required this.onSources,
    required this.onBroadcast,
    required this.onRefresh,
    required this.onCreate,
    required this.wide,
  });

  final List<AdminBab> babs;
  final int? pending;
  final VoidCallback onSearch;
  final VoidCallback onReview;
  final VoidCallback onImport;
  final VoidCallback onSources;

  /// «تنبيه للجميع» (N18).
  final VoidCallback onBroadcast;
  final VoidCallback onRefresh;
  final VoidCallback onCreate;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final published = babs.where((b) => b.published).length;
    final clips = babs.fold<int>(0, (sum, b) => sum + b.clipCount);
    final waiting = (pending ?? 0) > 0;
    final wait = Material(
      color: colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: waiting ? colors.accent : colors.line, width: waiting ? 1.5 : 1),
      ),
      shadowColor: colors.accent.withValues(alpha: 0.3),
      elevation: waiting ? 4 : 0,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onReview,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
          child: Row(
            children: [
              Text(
                pending == null ? '—' : '$pending',
                style: TextStyle(
                  fontFamily: kDisplayFont,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  height: 1.3,
                  color: colors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'اقتراحات تنتظر المراجعة',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: colors.ink),
                ),
              ),
              Icon(Icons.chevron_right, color: colors.muted),
            ],
          ),
        ),
      ),
    );
    ButtonStyle tool() => TextButton.styleFrom(
      backgroundColor: colors.chip,
      foregroundColor: colors.ink,
      iconColor: colors.primary,
      minimumSize: const Size(0, 52),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, fontFamily: kUiFont),
    );
    // The way into the admin's search (NEXT-TASKS N8): looks like a field, opens the search screen.
    final search = Semantics(
      container: true,
      button: true,
      label: 'بحث في الأبواب والمقاطع',
      excludeSemantics: true,
      child: Material(
        color: colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onSearch,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Icon(Icons.search, color: colors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('ابحث في الأبواب والمقاطع', style: TextStyle(fontSize: 15, color: colors.muted)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        search,
        const SizedBox(height: 10),
        wait,
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _Stat(value: '$published / ${babs.length}', label: 'أبواب منشورة'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _Stat(value: '$clips', label: 'مقاطع منشورة'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // Each tool keeps its natural width and they flow onto a second line when the column is narrow (the
        // phone, or the 380 list column beside an open bab on a wide screen, N25): never a label broken per letter.
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            TextButton.icon(
              style: tool(),
              onPressed: onImport,
              icon: const Icon(Icons.upload_outlined),
              label: const Text('استيراد'),
            ),
            TextButton.icon(
              style: tool(),
              onPressed: onSources,
              icon: const Icon(Icons.mic_none),
              label: const Text('المصادر'),
            ),
            TextButton.icon(
              style: tool(),
              onPressed: onBroadcast,
              icon: const Icon(Icons.campaign_outlined),
              label: const Text(BroadcastScreen.screenTitle),
            ),
            TextButton.icon(
              style: tool(),
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh),
              label: const Text('تحديث'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            Text(
              'الأبواب',
              style: TextStyle(fontFamily: kDisplayFont, fontSize: 19, fontWeight: FontWeight.w800, color: colors.ink),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 18),
              ),
              onPressed: onCreate,
              icon: const Icon(Icons.add),
              label: const Text('باب جديد'),
            ),
          ],
        ),
        SizedBox(height: wide ? 12 : 10),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: context.colors.card,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: context.colors.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          textDirection: TextDirection.ltr,
          style: TextStyle(
            fontFamily: kDisplayFont,
            fontSize: 24,
            fontWeight: FontWeight.w800,
            height: 1.4,
            color: context.colors.ink,
          ),
        ),
        Text(label, style: TextStyle(fontSize: 13.5, color: context.colors.muted)),
      ],
    ),
  );
}

/// The abwab as one grouped card, a line between each: name, clips, published or hidden. Each bab is its own list
/// item (one tall item made scrolling to a bab, and screen readers, land in the wrong place).
class _BabList extends StatelessWidget {
  const _BabList({required this.babs, required this.selectedId, required this.onTap, this.header, this.chosen});

  final List<AdminBab> babs;
  final int? selectedId;

  /// The abwab ticked for deleting; null: not choosing.
  final Set<int>? chosen;
  final ValueChanged<AdminBab> onTap;

  /// Shown above the abwab, scrolling with them.
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final first = header == null ? 0 : 1;
    if (babs.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          ?header,
          const EmptyView(message: 'لا توجد أبواب بعد. أضف أول باب.'),
        ],
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      itemCount: babs.length + first,
      itemBuilder: (context, index) {
        if (index < first) return header!;
        final i = index - first;
        final bab = babs[i];
        return _BabRow(
          bab: bab,
          chosen: chosen?.contains(bab.id),
          selected: bab.id == selectedId,
          isFirst: i == 0,
          isLast: i == babs.length - 1,
          onTap: () => onTap(bab),
        );
      },
    );
  }
}

/// One bab: a slice of the grouped card. Its outline is a 1px line around it: on top only for the first, and
/// below each one, which is the line between two abwab.
class _BabRow extends StatelessWidget {
  const _BabRow({
    required this.bab,
    required this.selected,
    required this.isFirst,
    required this.isLast,
    required this.onTap,
    this.chosen,
  });

  final AdminBab bab;

  /// Ticked for deleting (doc 39); null: not choosing, so the row shows no tick box.
  final bool? chosen;
  final bool selected;
  final bool isFirst;
  final bool isLast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // At large text a trailing pill squeezed long names into a narrow column: it then goes under the name.
    final pillUnder = MediaQuery.textScalerOf(context).scale(14) / 14 > 1.3;
    final pill = Pill(
      text: bab.published ? 'منشور' : 'مخفي',
      background: bab.published ? colors.acceptedBg : colors.expiredBg,
      foreground: bab.published ? colors.acceptedFg : colors.expiredFg,
    );
    BorderRadius radius(double r) =>
        BorderRadius.vertical(top: Radius.circular(isFirst ? r : 0), bottom: Radius.circular(isLast ? r : 0));
    return ClipRRect(
      borderRadius: radius(20),
      child: ColoredBox(
        color: colors.line,
        child: Padding(
          padding: EdgeInsets.fromLTRB(1, isFirst ? 1 : 0, 1, 1),
          child: ClipRRect(
            borderRadius: radius(19),
            child: Material(
              color: selected ? colors.chip : colors.card,
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                  child: Row(
                    children: [
                      if (chosen != null) ...[
                        Checkbox(value: chosen, onChanged: (_) => onTap()),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              bab.name,
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                height: 1.45,
                                color: colors.ink,
                              ),
                            ),
                            if (pillUnder)
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  pill,
                                  Text(
                                    clipsLabel(bab.clipCount),
                                    style: TextStyle(fontSize: 13.5, color: colors.muted),
                                  ),
                                ],
                              )
                            else
                              Text(clipsLabel(bab.clipCount), style: TextStyle(fontSize: 13.5, color: colors.muted)),
                          ],
                        ),
                      ),
                      if (!pillUnder) ...[const SizedBox(width: 8), pill],
                      const SizedBox(width: 4),
                      Icon(Icons.chevron_right, size: 20, color: colors.muted),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
