import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/messages.dart';
import '../../common/link_icon.dart';
import '../../common/widgets.dart';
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
        body: LitBody(
          child: AdminBabView(
            bab: _bab,
            top: PageHeader(
              title: _bab.name,
              back: true,
              padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
              footer: LitLine('${clipsLabel(_bab.clipCount)} · ${_bab.published ? 'منشور' : 'مخفي'}'),
            ),
            onChanged: (b) => setState(() => _bab = b),
            onDeleted: () => Navigator.of(context).pop(),
          ),
        ),
      );
}

/// One bab for the admin: publish or hide it, edit it, add items, and drag its items into order.
/// Used on its own screen (phones) and as the right-hand pane of the dashboard (wide screens).
class AdminBabView extends StatefulWidget {
  const AdminBabView({super.key, required this.bab, this.top, this.onChanged, this.onDeleted});

  final AdminBab bab;

  /// Above the bab's settings, scrolling with them: the page title on its own screen.
  final Widget? top;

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

  /// The clips ticked for deleting together (doc 39); null: not choosing.
  Set<int>? _chosen;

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
      final saved = await AppScope.of(context).admin.updateBab(
        _bab.id,
        slug: form.slug,
        name: form.name,
        description: form.description,
        sortOrder: form.sortOrder,
        published: form.published,
      );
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
          saved = await admin.updateBab(
            _bab.id,
            slug: form.slug,
            name: form.name,
            description: form.description,
            sortOrder: form.sortOrder,
            published: form.published,
          );
        },
      ),
    );
    final bab = saved;
    if (bab == null || !mounted) return;
    setState(() => _bab = bab);
    widget.onChanged?.call(bab);
  }

  /// Deletes the bab, with the clips that are only in it (doc 39): the dialog first says how many go with it.
  Future<void> _delete() async {
    final messenger = ScaffoldMessenger.of(context);
    final admin = AppScope.of(context).admin;
    try {
      final going = await admin.deleteBabs([_bab.id], dryRun: true);
      if (!mounted) return;
      final sure = await confirmDelete(context, title: 'حذف ${_bab.name}؟', body: deleteBabsBody(going));
      if (!sure || !mounted) return;
      await admin.deleteBabs([_bab.id]);
      messenger.showSnackBar(SnackBar(content: Text('حُذف ${_bab.name}')));
      widget.onDeleted?.call();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    }
  }

  /// Deletes the ticked clips together (doc 39), after one confirm.
  Future<void> _deleteChosen() async {
    final chosen = _chosen;
    if (chosen == null || chosen.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    final admin = AppScope.of(context).admin;
    final sure = await confirmDelete(
      context,
      title: chosen.length == 1 ? 'حذف مقطع واحد؟' : 'حذف ${chosen.length} مقاطع؟',
      body: 'تُحذف نهائيًا من كل الأبواب ولا يمكن التراجع. ما جاء من اقتراح مقبول يبقى اقتراحه عند صاحبه، بلا مقطع.',
    );
    if (!sure || !mounted) return;
    try {
      final n = await admin.deleteClips(chosen.toList());
      messenger.showSnackBar(SnackBar(content: Text(n == 1 ? 'حُذف مقطع واحد' : 'حُذف $n مقاطع')));
      setState(() => _chosen = null);
      await _loadClips();
      _reportClipCount();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    }
  }

  Future<void> _togglePublished(bool published) => _save(
    BabForm(
      slug: _bab.slug,
      name: _bab.name,
      description: _bab.description,
      sortOrder: _bab.sortOrder,
      published: published,
    ),
  );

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
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClipEditorScreen(clipId: clipId, babId: _bab.id),
      ),
    );
    if (!mounted) return;
    await _loadClips();
    _reportClipCount();
  }

  /// Tells a list beside this view how many clips users now see in the bab.
  void _reportClipCount() {
    final published = _clips?.where((c) => c.published).length ?? _bab.clipCount;
    widget.onChanged?.call(
      AdminBab(
        id: _bab.id,
        slug: _bab.slug,
        name: _bab.name,
        description: _bab.description,
        sortOrder: _bab.sortOrder,
        published: _bab.published,
        clipCount: published,
      ),
    );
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
      messenger.showSnackBar(
        SnackBar(content: Text(published ? 'المقطع ظاهر للمستخدمين الآن.' : 'أُخفي المقطع عن المستخدمين.')),
      );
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
      setState(
        () => _clips = [
          for (final x in _clips ?? const <RankedClip>[])
            x.clip.id == c.clip.id ? RankedClip(clip: saved.clip, sortKey: x.sortKey, published: x.published) : x,
        ],
      );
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
    final colors = context.colors;
    final clips = _clips;
    // The bab's settings scroll with its clips, so a large font or a short (landscape) screen
    // never squeezes the list to nothing.
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ?widget.top,
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'منشور',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: colors.ink),
                    ),
                    subtitle: Text(
                      _bab.published ? 'يظهر للمستخدمين' : 'مخفي عن المستخدمين',
                      style: TextStyle(color: colors.muted),
                    ),
                    value: _bab.published,
                    onChanged: _togglePublished,
                  ),
                  if (_bab.description != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(_bab.description!, style: TextStyle(fontSize: 15, color: colors.muted, height: 1.6)),
                    ),
                  ButtonRow(
                    flex: const [1, 0],
                    // Side by side only with room for both labels on one line (a 375-wide iPhone stacks them).
                    minWidth: 340,
                    spacing: 10,
                    children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                        onPressed: () => _openEditor(),
                        icon: const Icon(Icons.add),
                        label: const Text('أضف مقطعًا'),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
                        onPressed: _edit,
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('تعديل الباب'),
                      ),
                    ],
                  ),
                  if (widget.onDeleted != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: colors.error, minimumSize: const Size(0, 48)),
                        onPressed: _delete,
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('حذف هذا الباب'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (clips != null && clips.isNotEmpty)
          SelectionBar(
            chosen: _chosen?.length,
            total: clips.length,
            what: 'المقاطع',
            onStart: () => setState(() => _chosen = {}),
            onAll: () => setState(() => _chosen = {for (final c in clips) c.clip.id}),
            onCancel: () => setState(() => _chosen = null),
            onDelete: _deleteChosen,
          ),
        if (clips != null && clips.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
            child: Text(
              'اسحب المقاطع لترتيبها كما تظهر للمستخدمين',
              style: TextStyle(fontSize: 14, color: colors.muted),
            ),
          ),
      ],
    );
    const padding = EdgeInsets.fromLTRB(20, 0, 20, 24);
    if (_error != null) {
      return ListView(padding: padding, children: [header, ErrorView(error: _error!, onRetry: _loadClips)]);
    }
    if (clips == null) return ListView(padding: padding, children: [header, const LoadingView()]);
    if (clips.isEmpty) {
      return ListView(
        padding: padding,
        children: [
          header,
          const EmptyView(message: 'لا مقاطع في هذا الباب بعد. أضف أول مقطع.'),
        ],
      );
    }
    final chosen = _chosen;
    return ReorderableListView.builder(
      header: header,
      padding: padding,
      itemCount: clips.length,
      onReorderItem: _reorder,
      itemBuilder: (context, i) {
        final c = clips[i];
        return Padding(
          key: ValueKey(c.clip.id),
          padding: const EdgeInsets.only(bottom: 10),
          child: _AdminClipRow(
            index: i,
            item: c,
            busy: _saving.contains(c.clip.id),
            chosen: chosen?.contains(c.clip.id),
            onOpen: chosen != null
                ? () => setState(() => chosen.contains(c.clip.id) ? chosen.remove(c.clip.id) : chosen.add(c.clip.id))
                : () => _openEditor(clipId: c.clip.id),
            onLength: (to) => _setLength(c, to),
            onPublished: (v) => _setClipPublished(c, v),
          ),
        );
      },
    );
  }
}

/// One clip in the admin's bab: its place, picture, title, length (a menu), links, times and show/hide switch.
class _AdminClipRow extends StatelessWidget {
  const _AdminClipRow({
    required this.index,
    required this.item,
    required this.busy,
    required this.onOpen,
    required this.onLength,
    required this.onPublished,
    this.chosen,
  });

  final int index;
  final RankedClip item;
  final bool busy;

  /// Ticked for deleting (doc 39); null: the admin is not choosing, so the row has its drag handle.
  final bool? chosen;
  final VoidCallback onOpen;
  final ValueChanged<ClipLength> onLength;
  final ValueChanged<bool> onPublished;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final c = item.clip;
    final narrow = MediaQuery.sizeOf(context).width / (MediaQuery.textScalerOf(context).scale(14) / 14) < 330;
    final meta = [
      if (c.source != null) c.source!.name,
      c.endSec == null ? 'من ${clock(c.startSec)}' : '${clock(c.startSec)} – ${clock(c.endSec!)}',
      if (!c.useVideoPicture) 'صورة سُبُل',
      if (!item.published) 'مخفي',
    ].join(' · ');
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(kCardRadius),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(6, 12, 10, 12),
          child: Row(
            children: [
              if (chosen != null)
                Checkbox(value: chosen, onChanged: (_) => onOpen())
              else
                ReorderableDragStartListener(
                  index: index,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                    child: Icon(Icons.drag_handle, color: colors.muted),
                  ),
                ),
              Text(
                '${index + 1}',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: colors.primary),
              ),
              const SizedBox(width: 10),
              if (!narrow) ...[
                VideoThumb(url: c.picture, width: 96, height: 54, radius: 14),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: kDisplayFont,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        height: 1.5,
                        color: colors.ink,
                      ),
                    ),
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (c.isPlaylist) const PlaylistTag() else LengthTag(length: c.length, onChanged: busy ? null : onLength),
                        // Which links it has, so the admin sees the clips still missing their audio link.
                        if (c.links.isNotEmpty) LinkMarks(links: c.links),
                      ],
                    ),
                    Text(meta, style: TextStyle(fontSize: 13, color: colors.muted, height: 1.5)),
                  ],
                ),
              ),
              Tooltip(
                message: item.published ? 'ظاهر للمستخدمين' : 'مخفي عن المستخدمين',
                child: Switch(value: item.published, onChanged: busy ? null : onPublished),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
