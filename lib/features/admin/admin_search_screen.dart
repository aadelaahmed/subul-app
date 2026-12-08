import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/widgets.dart';
import '../../models/models.dart';
import 'admin_bab_screen.dart';
import 'clip_editor_screen.dart';

/// The admin's search over abwab and clips (Adel, 8 Dec 2026, NEXT-TASKS N8), opened from the dashboard. Hidden ones
/// are found too, marked «مخفي». A bab opens the admin bab, a clip its editor; coming back searches again, since the
/// admin may have changed what was found.
class AdminSearchScreen extends StatefulWidget {
  const AdminSearchScreen({super.key});

  /// What the screen says before a search: what can be typed.
  static const hint = 'اكتب حرفين أو أكثر من اسم باب أو جملته، أو من عنوان مقطع أو ملخصه أو مصدره، أو الصق رابط المقطع. '
      'الهمزات والتشكيل لا تهم.';

  @override
  State<AdminSearchScreen> createState() => _AdminSearchScreenState();
}

class _AdminSearchScreenState extends State<AdminSearchScreen> {
  final _field = TextEditingController();
  Timer? _debounce;

  /// The latest search asked; an answer to an older one is dropped (typing goes on while one is on its way).
  int _asked = 0;
  AdminSearch? _result;
  Object? _error;
  bool _loading = false;

  /// A search starts at two characters, or at a number (a clip's id).
  static bool _searchable(String q) => q.trim().length >= 2 || RegExp(r'^\d+$').hasMatch(q.trim());

  @override
  void dispose() {
    _debounce?.cancel();
    _field.dispose();
    super.dispose();
  }

  void _onChanged(String _) {
    _debounce?.cancel();
    setState(() {}); // the clear button follows the text
    _debounce = Timer(const Duration(milliseconds: 350), _search);
  }

  Future<void> _search() async {
    _debounce?.cancel();
    final q = _field.text.trim();
    final asked = ++_asked;
    if (!_searchable(q)) {
      setState(() {
        _result = null;
        _error = null;
        _loading = false;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await AppScope.of(context).admin.search(q);
      if (!mounted || asked != _asked) return;
      setState(() {
        _result = result;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || asked != _asked) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _clear() {
    _field.clear();
    _onChanged('');
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted && _searchable(_field.text)) await _search();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final q = _field.text.trim();
    final result = _result;
    return Scaffold(
      body: PageBody(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            const PageHeader(
              title: 'بحث',
              subtitle: 'في الأبواب والمقاطع، والمخفي منها أيضًا.',
              back: true,
              padding: EdgeInsets.fromLTRB(0, 12, 0, 12),
            ),
            TextField(
              controller: _field,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: _onChanged,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                labelText: 'ابحث',
                hintText: 'اسم باب، عنوان مقطع، أو رابطه',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _field.text.isEmpty
                    ? null
                    : IconButton(tooltip: 'امسح', icon: const Icon(Icons.close), onPressed: _clear),
              ),
            ),
            SizedBox(height: 4, child: _loading && result != null ? const LinearProgressIndicator(minHeight: 2) : null),
            const SizedBox(height: 12),
            if (!_searchable(q))
              Text(AdminSearchScreen.hint, style: TextStyle(fontSize: 15, height: 1.7, color: colors.muted))
            else if (_error != null)
              ErrorView(error: _error!, onRetry: _search)
            else if (result == null)
              const LoadingView()
            else if (result.isEmpty)
              EmptyView(message: 'لا شيء يطابق «${result.query}».', icon: Icons.search_off)
            else ...[
              if (result.abwab.isNotEmpty) ...[
                _SectionTitle(title: 'الأبواب', shown: result.abwab.length, total: result.abwabTotal),
                GroupCard(children: [
                  for (final bab in result.abwab)
                    GroupRow(
                      icon: Icons.folder_outlined,
                      title: bab.name,
                      subtitle: '${clipsLabel(bab.clipCount)} · ${bab.published ? 'منشور' : 'مخفي'}',
                      onTap: () => _open(AdminBabScreen(bab: bab)),
                    ),
                ]),
                const SizedBox(height: 18),
              ],
              if (result.clips.isNotEmpty) ...[
                _SectionTitle(title: 'المقاطع', shown: result.clips.length, total: result.clipsTotal),
                for (final hit in result.clips) ...[
                  _ClipHitRow(hit: hit, onTap: () => _open(ClipEditorScreen(clipId: hit.clip.id))),
                  const SizedBox(height: 10),
                ],
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// «المقاطع · 12», or «يظهر أول 20 من 35» when there are more than shown.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.shown, required this.total});

  final String title;
  final int shown;
  final int total;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(spacing: 10, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('$title · $total',
            style: TextStyle(fontFamily: kDisplayFont, fontSize: 18, fontWeight: FontWeight.w800, color: colors.ink)),
        if (total > shown) Text('يظهر أول $shown', style: TextStyle(fontSize: 13.5, color: colors.muted)),
      ]),
    );
  }
}

/// A clip found: its picture (when there is room), title, the abwab it is in, and «مخفي» when users don't see it.
class _ClipHitRow extends StatelessWidget {
  const _ClipHitRow({required this.hit, required this.onTap});

  final AdminSearchHit hit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final c = hit.clip;
    final where = hit.babs.isEmpty ? 'ليس في باب' : hit.babs.map((b) => b.name).join('، ');
    return Card(
      child: InkWell(
        onTap: onTap,
        customBorder: Theme.of(context).cardTheme.shape,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: LayoutBuilder(builder: (context, box) {
            final roomy = box.maxWidth >= 300 && MediaQuery.textScalerOf(context).scale(14) / 14 <= 1.3;
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (roomy) ...[
                VideoThumb(url: c.picture, width: 96, height: 54, radius: 14),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.title,
                      style: TextStyle(
                          fontFamily: kDisplayFont, fontSize: 16, fontWeight: FontWeight.w700, height: 1.5, color: colors.ink)),
                  const SizedBox(height: 2),
                  Text(where, style: TextStyle(fontSize: 13.5, height: 1.5, color: colors.muted)),
                  if (!hit.published) ...[
                    const SizedBox(height: 6),
                    Pill(text: 'مخفي', background: colors.expiredBg, foreground: colors.expiredFg),
                  ],
                ]),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right, color: colors.muted), // mirrors in RTL: points forward
            ]);
          }),
        ),
      ),
    );
  }
}
