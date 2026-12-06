import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/appearance.dart';
import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/widgets.dart';
import '../../models/models.dart';
import '../../notifications/reminders_screen.dart';
import '../bab/bab_screen.dart';

/// Home: every published bab, in the admin's order. Tapping one opens its clips.
class AbwabScreen extends StatefulWidget {
  const AbwabScreen({super.key, this.onAccount});

  /// The account button in the header (the shell switches to the account tab).
  final VoidCallback? onAccount;

  @override
  State<AbwabScreen> createState() => _AbwabScreenState();
}

class _AbwabScreenState extends State<AbwabScreen> {
  Future<List<Bab>>? _babs;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _babs ??= AppScope.of(context).api.babs();
  }

  Future<void> _reload() async {
    final next = AppScope.of(context).api.babs();
    // A block body: an arrow would return the Future, which setState rejects (retry used to throw).
    setState(() {
      _babs = next;
    });
    await next.catchError((Object _) => <Bab>[]);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _reload,
        child: CustomScrollView(slivers: [
          SliverToBoxAdapter(child: _Header(onAccount: widget.onAccount)),
          const SliverToBoxAdapter(child: ReminderPromptCard()),
          FutureBuilder<List<Bab>>(
            future: _babs,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const SliverToBoxAdapter(child: LoadingView());
              }
              if (snap.hasError) {
                return SliverToBoxAdapter(child: ErrorView(error: snap.error!, onRetry: _reload));
              }
              final babs = snap.data!;
              if (babs.isEmpty) {
                return const SliverToBoxAdapter(child: EmptyView(message: 'لا توجد أبواب منشورة بعد.'));
              }
              return SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                sliver: _BabGrid(babs: babs),
              );
            },
          ),
        ]),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({this.onAccount});

  final VoidCallback? onAccount;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final round = IconButton.styleFrom(backgroundColor: colors.chip, foregroundColor: colors.ink);
    final appearance = AppScope.of(context).appearance;
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('سُبُل',
                style: TextStyle(
                    fontFamily: kDisplayFont, fontSize: 40, fontWeight: FontWeight.w700, color: colors.primary, height: 1.1)),
          ),
          if (AppScope.of(context).reminders?.supported ?? false) ...[
            IconButton.filledTonal(
              tooltip: 'التذكيرات',
              style: round,
              onPressed: () =>
                  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RemindersScreen())),
              icon: const Icon(Icons.notifications_none),
            ),
            const SizedBox(width: 8),
          ],
          if (appearance != null) ...[
            AppearanceButton(appearance: appearance, style: round),
            const SizedBox(width: 8),
          ],
          if (onAccount != null)
            IconButton.filledTonal(
              tooltip: 'حسابي',
              style: round,
              onPressed: onAccount,
              icon: const Icon(Icons.person_outline),
            ),
        ]),
        const SizedBox(height: 6),
        Text('ادخل الباب الذي تحتاجه الآن، وابدأ بمقطع قصير.',
            style: TextStyle(fontSize: 15, color: colors.muted, height: 1.6)),
      ]),
    );
  }
}

/// The abwab as cards, two per row when they fit and one per row otherwise.
///
/// Cards take the height their text needs (no fixed tile height), so a long bab name or the phone's
/// largest font size never overflows or gets cut: the two cards of a row share the taller height.
class _BabGrid extends StatelessWidget {
  const _BabGrid({required this.babs});

  final List<Bab> babs;

  static const _gap = 12.0;

  /// The narrowest a card may be at normal text size; it grows with the user's font size.
  static const _minCardWidth = 130.0;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(100) / 100;
    return SliverLayoutBuilder(builder: (context, constraints) {
      final twoFit = (constraints.crossAxisExtent - _gap) / 2 >= _minCardWidth * textScale;
      final perRow = twoFit ? 2 : 1;
      final rows = (babs.length / perRow).ceil();
      return SliverList.builder(
        itemCount: rows,
        itemBuilder: (context, row) {
          final first = row * perRow;
          final Widget content = perRow == 1
              ? _BabCard(bab: babs[first])
              : IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(child: _BabCard(bab: babs[first])),
                    const SizedBox(width: _gap),
                    Expanded(child: first + 1 < babs.length ? _BabCard(bab: babs[first + 1]) : const SizedBox()),
                  ]),
                );
          return Padding(padding: EdgeInsets.only(bottom: row == rows - 1 ? 0 : _gap), child: content);
        },
      );
    });
  }
}

class _BabCard extends StatelessWidget {
  const _BabCard({required this.bab});

  final Bab bab;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => BabScreen(bab: bab))),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 116), // keeps short cards as tall as before
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween, // clip count at the bottom of a stretched card
              children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // The full name, on as many lines as it needs: names are what people choose by.
                  Text(bab.name,
                      style: const TextStyle(
                          fontFamily: kDisplayFont, fontSize: 21, fontWeight: FontWeight.w700, height: 1.3)),
                  if ((bab.description ?? '').isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(bab.description!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: context.colors.muted, height: 1.5)),
                  ],
                ]),
                const SizedBox(height: 8),
                Text(clipsLabel(bab.clipCount),
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.colors.primary)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
