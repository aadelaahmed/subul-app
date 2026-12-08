import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/appearance.dart';
import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/widgets.dart';
import '../../models/models.dart';
import '../../notifications/reminders_screen.dart';
import '../bab/bab_screen.dart';

/// Home (design 13 «الرواق», screen 1): the band of star tiles, the wordmark with its star, «الأبواب», then every
/// published bab in the admin's order as an arch with a star in its crown, two arches to a row (one on a narrow screen
/// or with large text). Tapping one opens its clips.
class AbwabScreen extends StatefulWidget {
  const AbwabScreen({super.key, this.onAccount});

  /// Kept for callers; the account is the third tab (the design has no account button in the header).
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
    return PageBody(
      child: RefreshIndicator(
        onRefresh: _reload,
        child: CustomScrollView(
          slivers: [
            const SliverToBoxAdapter(child: _Header()),
            const SliverToBoxAdapter(child: ReminderPromptCard()),
            FutureBuilder<List<Bab>>(
              future: _babs,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const SliverToBoxAdapter(child: LoadingView());
                }
                if (snap.hasError) {
                  return SliverToBoxAdapter(
                    child: ErrorView(error: snap.error!, onRetry: _reload),
                  );
                }
                final babs = snap.data!;
                if (babs.isEmpty) {
                  return const SliverToBoxAdapter(child: EmptyView(message: 'لا توجد أبواب منشورة بعد.'));
                }
                return SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
                  sliver: SliverLayoutBuilder(
                    builder: (context, constraints) {
                      // As many arches to a row as keep about 152 px each at the text size in use (the design's
                      // `minmax(9.5rem, 1fr)`): two on a phone, a colonnade on a tablet or the web; one at large text.
                      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
                      final columns = math.max(1, ((constraints.crossAxisExtent + 12) / (152 * scale + 12)).floor());
                      final rows = (babs.length / columns).ceil();
                      return SliverList.separated(
                        itemCount: rows,
                        separatorBuilder: (context, i) => const SizedBox(height: 12),
                        // Each row is its own item (and the arches in it share its height), so a row scrolls into view
                        // whole.
                        itemBuilder: (context, row) => IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var k = 0; k < columns; k++) ...[
                                if (k > 0) const SizedBox(width: 12),
                                Expanded(
                                  child: row * columns + k < babs.length
                                      ? _BabArch(bab: babs[row * columns + k])
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// The wordmark with its star, the two arch buttons, and the greeting.
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final appearance = AppScope.of(context).appearance;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const StarMark(size: 26),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'سُبُل',
                  style: TextStyle(
                    fontFamily: kDisplayFont,
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    color: colors.ink,
                    height: 1.3,
                  ),
                ),
              ),
              if (appearance != null) ...[
                AppearanceButton(appearance: appearance, style: archIconButton(context)),
                const SizedBox(width: 8),
              ],
              if (AppScope.of(context).reminders?.supported ?? false)
                IconButton(
                  tooltip: 'التذكيرات',
                  style: archIconButton(context),
                  onPressed: () =>
                      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RemindersScreen())),
                  icon: const Icon(Icons.notifications_none),
                ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'الأبواب',
            style: TextStyle(fontFamily: kDisplayFont, fontSize: 30, fontWeight: FontWeight.w700, height: 1.35),
          ),
          const SizedBox(height: 2),
          Text(
            'ادخل من الباب الأقرب لحالك اليوم، وابدأ بمقطع قصير.',
            style: TextStyle(fontSize: 16, color: colors.muted, height: 1.6),
          ),
        ],
      ),
    );
  }
}

/// One bab: an arch with a star in its crown, the bab's name, who it is for, and how many clips.
class _BabArch extends StatelessWidget {
  const _BabArch({required this.bab});

  final Bab bab;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ArchCard(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => BabScreen(bab: bab))),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const StarMark(size: 22),
          const SizedBox(height: 8),
          // The full name, on as many lines as it needs: names are what people choose by.
          Text(
            bab.name,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: kDisplayFont,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              height: 1.45,
              color: colors.ink,
            ),
          ),
          if ((bab.description ?? '').isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              bab.description!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: colors.muted, height: 1.5),
            ),
          ],
          const Spacer(),
          const SizedBox(height: 8),
          Text(
            clipsLabel(bab.clipCount),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: colors.primary),
          ),
        ],
      ),
    );
  }
}
