import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/widgets.dart';
import '../../models/models.dart';
import 'admin_bab_screen.dart';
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
              slug: form.slug, name: form.name, description: form.description, sortOrder: form.sortOrder,
              published: form.published);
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

  void _openSources() =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SourcesScreen()));

  @override
  Widget build(BuildContext context) {
    final babs = _babs;
    // Screen width in "unscaled" pixels: with a large font the labelled buttons no longer fit.
    final roomy = MediaQuery.sizeOf(context).width / (MediaQuery.textScalerOf(context).scale(14) / 14);
    return Scaffold(
      appBar: AppBar(
        title: const Text('لوحة التحكم', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          IconButton(tooltip: 'استيراد مقاطع', icon: const Icon(Icons.upload_file), onPressed: _openImport),
          if (roomy >= 600)
            TextButton.icon(onPressed: _openSources, icon: const Icon(Icons.podcasts), label: const Text('المصادر'))
          else
            IconButton(tooltip: 'المصادر', icon: const Icon(Icons.podcasts), onPressed: _openSources),
          IconButton(tooltip: 'تحديث', icon: const Icon(Icons.refresh), onPressed: _load),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: roomy >= 340
                ? FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                    onPressed: _createBab,
                    icon: const Icon(Icons.add),
                    label: const Text('باب جديد'),
                  )
                : IconButton.filled(tooltip: 'باب جديد', icon: const Icon(Icons.add), onPressed: _createBab),
          ),
        ],
      ),
      body: _error != null
          ? ErrorView(error: _error!, onRetry: _load)
          : babs == null
              ? const LoadingView()
              : LayoutBuilder(builder: (context, size) {
                  // Side by side needs height too: with a keyboard up (a dialog open) or very large text on
                  // a landscape screen, the one-list phone layout is used instead.
                  final wide = size.maxWidth >= AdminDashboardScreen.wideFrom && size.maxHeight >= 420;
                  final header = _Totals(
                    babs: babs,
                    pending: _pending,
                    onReview: _openReview,
                    // Inside the list, whose own padding already gives the sides.
                    padding: wide ? const EdgeInsets.fromLTRB(16, 4, 16, 12) : const EdgeInsets.only(top: 4, bottom: 4),
                  );
                  final list = _BabList(
                    babs: babs,
                    selectedId: wide ? _selectedId : null,
                    onTap: (b) => wide ? setState(() => _selectedId = b.id) : _openOnPhone(b),
                    // On phones the totals scroll with the list: at large text they are tall enough to
                    // leave the list no room.
                    header: wide ? null : header,
                  );
                  if (!wide) return list;
                  final selected = babs.where((b) => b.id == _selectedId).firstOrNull;
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    header,
                    Expanded(
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        SizedBox(width: 340, child: list),
                        const VerticalDivider(width: 1),
                        Expanded(
                          child: selected == null
                              // Scrolls when the pane is short (landscape, large text, a keyboard up for a dialog).
                              ? const SingleChildScrollView(child: EmptyView(message: 'اختر بابًا لترى مقاطعه.'))
                              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                                    child: Text(selected.name,
                                        style: const TextStyle(
                                            fontFamily: kDisplayFont, fontSize: 26, fontWeight: FontWeight.w700)),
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
                                ]),
                        ),
                      ]),
                    ),
                  ]);
                }),
    );
  }
}

/// Three numbers the admin checks first.
class _Totals extends StatelessWidget {
  const _Totals({required this.babs, required this.pending, required this.onReview, required this.padding});

  final List<AdminBab> babs;
  final int? pending;
  final VoidCallback onReview;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final published = babs.where((b) => b.published).length;
    final clips = babs.fold<int>(0, (sum, b) => sum + b.clipCount);
    return Padding(
      padding: padding,
      child: Row(children: [
        Expanded(child: _Stat(value: '$published / ${babs.length}', label: 'أبواب منشورة')),
        const SizedBox(width: 10),
        Expanded(child: _Stat(value: '$clips', label: 'مقاطع منشورة')),
        const SizedBox(width: 10),
        Expanded(
          child: _Stat(
            value: pending == null ? '—' : '$pending',
            label: 'اقتراحات تنتظر',
            highlight: (pending ?? 0) > 0,
            onTap: onReview,
          ),
        ),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.highlight = false, this.onTap});

  final String value;
  final String label;
  final bool highlight;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
        color: highlight ? context.colors.pendingBg : null,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(value,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: highlight ? context.colors.pendingFg : context.colors.primary)),
              const SizedBox(height: 2),
              Text(label, style: TextStyle(fontSize: 12, color: context.colors.muted)),
            ]),
          ),
        ),
      );
}

class _BabList extends StatelessWidget {
  const _BabList({required this.babs, required this.selectedId, required this.onTap, this.header});

  final List<AdminBab> babs;
  final int? selectedId;
  final ValueChanged<AdminBab> onTap;

  /// Shown above the abwab, scrolling with them.
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    const empty = EmptyView(message: 'لا توجد أبواب بعد. أضف أول باب.');
    if (babs.isEmpty) {
      return header == null
          ? empty
          : ListView(padding: const EdgeInsets.symmetric(horizontal: 16), children: [header!, empty]);
    }
    final first = header == null ? 0 : 1;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      itemCount: babs.length + first,
      separatorBuilder: (context, index) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        if (index < first) return header!;
        final bab = babs[index - first];
        return Card(
          color: bab.id == selectedId ? context.colors.acceptedBg : null,
          child: ListTile(
            title: Text(bab.name,
                style: const TextStyle(fontFamily: kDisplayFont, fontSize: 19, fontWeight: FontWeight.w700)),
            // The status sits under the name: as a trailing pill it squeezed long names at large text.
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
                Pill(
                  text: bab.published ? 'منشور' : 'مخفي',
                  background: bab.published ? context.colors.acceptedBg : context.colors.expiredBg,
                  foreground: bab.published ? context.colors.acceptedFg : context.colors.expiredFg,
                ),
                Text(clipsLabel(bab.clipCount), style: const TextStyle(fontSize: 12.5)),
              ]),
            ),
            onTap: () => onTap(bab),
          ),
        );
      },
    );
  }
}
