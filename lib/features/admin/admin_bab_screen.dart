import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/messages.dart';
import '../../common/link_icon.dart';
import '../../common/widgets.dart';
import '../../core/api_exception.dart';
import '../../models/models.dart';
import 'admin_babs_screen.dart';
import 'clip_editor_screen.dart';

/// Admin, on a phone: one bab on its own screen.
class AdminBabScreen extends StatefulWidget {
  const AdminBabScreen({super.key, required this.bab});

  final AdminBab bab;

  @override
  State<AdminBabScreen> createState() => _AdminBabScreenState();
}

class _AdminBabScreenState extends State<AdminBabScreen> {
  late AdminBab _bab = widget.bab;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(_bab.name, style: const TextStyle(fontFamily: kDisplayFont, fontWeight: FontWeight.w700))),
        body: AdminBabView(
          bab: _bab,
          onChanged: (b) => setState(() => _bab = b),
          onDeleted: () => Navigator.of(context).pop(),
        ),
      );
}

/// One bab for the admin: publish or hide it, edit it, add items, and drag its items into order.
/// Used on its own screen (phones) and as the right-hand pane of the dashboard (wide screens).
class AdminBabView extends StatefulWidget {
  const AdminBabView({super.key, required this.bab, this.onChanged, this.onDeleted});

  final AdminBab bab;

  /// Told when the bab's fields or its items change, so a list beside it can refresh.
  final ValueChanged<AdminBab>? onChanged;

  /// Called after the bab was deleted (only an empty bab can be). Null hides the delete action.
  final VoidCallback? onDeleted;

  @override
  State<AdminBabView> createState() => _AdminBabViewState();
}

class _AdminBabViewState extends State<AdminBabView> {
  late AdminBab _bab = widget.bab;
  List<RankedClip>? _clips;
  Object? _error;

  /// Clips whose show/hide switch is waiting for the server.
  final Set<int> _saving = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadClips());
  }

  Future<void> _loadClips() async {
    setState(() => _error = null);
    try {
      final clips = await AppScope.of(context).admin.babClips(_bab.id);
      if (mounted) setState(() => _clips = clips);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _save(BabForm form) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final saved = await AppScope.of(context).admin.updateBab(_bab.id,
          slug: form.slug, name: form.name, description: form.description, sortOrder: form.sortOrder, published: form.published);
      setState(() => _bab = saved);
      widget.onChanged?.call(saved);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    }
  }

  Future<void> _edit() async {
    final admin = AppScope.of(context).admin;
    AdminBab? saved;
    // The dialog saves itself and stays open on errors (e.g. a slug already in use).
    await showDialog<BabForm>(
      context: context,
      builder: (_) => BabFormDialog(
        initial: _bab,
        onSave: (form) async {
          saved = await admin.updateBab(_bab.id,
              slug: form.slug, name: form.name, description: form.description, sortOrder: form.sortOrder,
              published: form.published);
        },
      ),
    );
    final bab = saved;
    if (bab == null || !mounted) return;
    setState(() => _bab = bab);
    widget.onChanged?.call(bab);
  }

  Future<void> _delete() async {
    final messenger = ScaffoldMessenger.of(context);
    final admin = AppScope.of(context).admin;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('حذف ${_bab.name}؟'),
        content: const Text('يُحذف الباب نهائيًا ولا يمكن التراجع. إن أردت إيقافه مؤقتًا فأخفِه بدل حذفه.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: context.colors.danger, foregroundColor: Colors.white, minimumSize: const Size(88, 44)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    try {
      await admin.deleteBab(_bab.id);
      messenger.showSnackBar(SnackBar(content: Text('حُذف ${_bab.name}')));
      widget.onDeleted?.call();
    } on ApiException catch (e) {
      // 409: clips were added meanwhile (the server says so), or suggestions point to this bab.
      final hasClips = e.message.contains('are only in this bab');
      messenger.showSnackBar(SnackBar(
          content: Text(errorMessage(e,
              conflict: hasClips ? null : 'لا يمكن حذف هذا الباب لأن اقتراحات تشير إليه. أخفِه بدل حذفه.'))));
      if (hasClips) await _loadClips();
    }
  }

  Future<void> _togglePublished(bool published) => _save(BabForm(
      slug: _bab.slug, name: _bab.name, description: _bab.description, sortOrder: _bab.sortOrder, published: published));

  Future<void> _reorder(int oldIndex, int newIndex) async {
    final before = List<RankedClip>.of(_clips!);
    final after = List<RankedClip>.of(before);
    // onReorderItem gives the index the item ends up at (the removed item is already counted).
    after.insert(newIndex, after.removeAt(oldIndex));
    setState(() => _clips = after);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final saved = await AppScope.of(context).admin.reorderBabClips(_bab.id, [for (final c in after) c.clip.id]);
      if (mounted) setState(() => _clips = saved);
    } catch (e) {
      if (mounted) setState(() => _clips = before);
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    }
  }

  Future<void> _openEditor({int? clipId}) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ClipEditorScreen(clipId: clipId, babId: _bab.id),
    ));
    if (!mounted) return;
    await _loadClips();
    _reportClipCount();
  }

  /// Tells a list beside this view how many clips users now see in the bab.
  void _reportClipCount() {
    final published = _clips?.where((c) => c.published).length ?? _bab.clipCount;
    widget.onChanged?.call(AdminBab(
      id: _bab.id,
      slug: _bab.slug,
      name: _bab.name,
      description: _bab.description,
      sortOrder: _bab.sortOrder,
      published: _bab.published,
      clipCount: published,
    ));
  }

  /// A clip's switch: shows the change at once and puts it back if the server refuses.
  Future<void> _setClipPublished(RankedClip c, bool published) async {
    final messenger = ScaffoldMessenger.of(context);
    final admin = AppScope.of(context).admin;
    setState(() {
      _saving.add(c.clip.id);
      _markPublished(c.clip.id, published);
    });
    try {
      await admin.setClipPublished(c.clip.id, published);
      if (!mounted) return;
      messenger.hideCurrentSnackBar(); // quick toggles: the latest message, not a queue of them
      messenger.showSnackBar(SnackBar(
        content: Text(published ? 'المقطع ظاهر للمستخدمين الآن.' : 'أُخفي المقطع عن المستخدمين.'),
      ));
      _reportClipCount();
    } catch (e) {
      if (mounted) setState(() => _markPublished(c.clip.id, !published));
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    } finally {
      if (mounted) setState(() => _saving.remove(c.clip.id));
    }
  }

  /// The length tag's menu on a clip: gives it another length.
  Future<void> _setLength(RankedClip c, ClipLength to) async {
    final messenger = ScaffoldMessenger.of(context);
    final admin = AppScope.of(context).admin;
    setState(() => _saving.add(c.clip.id));
    try {
      final saved = await admin.setClipLength(c.clip.id, to);
      if (!mounted) return;
      setState(() => _clips = [
            for (final x in _clips ?? const <RankedClip>[])
              x.clip.id == c.clip.id ? RankedClip(clip: saved.clip, sortKey: x.sortKey, published: x.published) : x,
          ]);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text('صار «${c.clip.title}» ${to.choice}.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    } finally {
      if (mounted) setState(() => _saving.remove(c.clip.id));
    }
  }

  void _markPublished(int clipId, bool published) => _clips = [
        for (final c in _clips ?? const <RankedClip>[])
          c.clip.id == clipId ? RankedClip(clip: c.clip, sortKey: c.sortKey, published: published) : c,
      ];

  @override
  Widget build(BuildContext context) {
    final clips = _clips;
    // The bab's settings scroll with its clips, so a large font or a short (landscape) screen
    // never squeezes the list to nothing.
    final header = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Card(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SwitchListTile(
              title: const Text('منشور'),
              subtitle: Text(_bab.published ? 'يظهر للمستخدمين' : 'مخفي عن المستخدمين'),
              value: _bab.published,
              onChanged: _togglePublished,
            ),
            if (_bab.description != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(_bab.description!, style: TextStyle(color: context.colors.muted, height: 1.6)),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: ButtonRow(flex: const [1, 0], minWidth: 300, children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                  onPressed: () => _openEditor(),
                  icon: const Icon(Icons.add),
                  label: const Text('أضف مقطعًا'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: _edit,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('تعديل الباب'),
                ),
              ]),
            ),
          ]),
        ),
      ),
      if (clips != null && clips.length > 1)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 4, 6),
          child: Text('اسحب المقاطع لترتيبها كما تظهر للمستخدمين',
              style: TextStyle(fontSize: 12.5, color: context.colors.muted)),
        ),
    ]);
    const padding = EdgeInsets.fromLTRB(16, 0, 16, 24);
    if (_error != null) return ListView(padding: padding, children: [header, ErrorView(error: _error!, onRetry: _loadClips)]);
    if (clips == null) return ListView(padding: padding, children: [header, const LoadingView()]);
    if (clips.isEmpty) {
      return ListView(padding: padding, children: [
        header,
        const EmptyView(message: 'لا مقاطع في هذا الباب بعد. أضف أول مقطع.'),
        if (widget.onDeleted != null)
          Center(
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: context.colors.rejectedFg),
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline),
              label: const Text('حذف هذا الباب'),
            ),
          ),
      ]);
    }
    return ReorderableListView.builder(
      header: header,
      padding: padding,
      itemCount: clips.length,
      onReorderItem: _reorder,
      itemBuilder: (context, i) {
        final c = clips[i];
        return Padding(
          key: ValueKey(c.clip.id),
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            child: ListTile(
              leading: Text('${i + 1}',
                  style: TextStyle(fontWeight: FontWeight.w700, color: context.colors.primary)),
              title: Text(c.clip.title, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                LengthTag(
                  length: c.clip.length,
                  onChanged: _saving.contains(c.clip.id) ? null : (to) => _setLength(c, to),
                ),
                // Which links it has, so the admin sees the clips still missing their audio link.
                if (c.clip.links.isNotEmpty) LinkMarks(links: c.clip.links),
                Text(
                  [
                    if (c.clip.source != null) c.clip.source!.name,
                    c.clip.endSec == null
                        ? 'من ${clock(c.clip.startSec)}'
                        : '${clock(c.clip.startSec)} – ${clock(c.clip.endSec!)}',
                    if (!c.published) 'مخفي',
                  ].join(' · '),
                  style: const TextStyle(fontSize: 12),
                ),
              ]),
              trailing: Tooltip(
                message: c.published ? 'ظاهر للمستخدمين' : 'مخفي عن المستخدمين',
                child: Switch(
                  value: c.published,
                  onChanged: _saving.contains(c.clip.id) ? null : (v) => _setClipPublished(c, v),
                ),
              ),
              onTap: () => _openEditor(clipId: c.clip.id),
            ),
          ),
        );
      },
    );
  }
}
