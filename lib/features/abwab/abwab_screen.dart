import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/appearance.dart';
import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/widgets.dart';
import '../../models/models.dart';
import '../../notifications/reminders_screen.dart';
import '../bab/bab_screen.dart';
import 'announcement_card.dart';

/// Home (design 9 «السراج», screens 1–2): the lamp's light at the top, «نورٌ لكل حال», then every published bab in
/// the admin's order, one card per row with a glowing amber edge. Tapping one opens its clips.
class AbwabScreen extends StatefulWidget {
  const AbwabScreen({super.key, this.onAccount});

  /// Kept for callers; the account is the third tab (the design has no account button in the header).
  final VoidCallback? onAccount;

  @override
  State<AbwabScreen> createState() => _AbwabScreenState();
}

class _AbwabScreenState extends State<AbwabScreen> {
  Future<List<Bab>>? _babs;

  /// Pull to refresh asks for the newest announcement too.
  int _generation = 0;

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
      _generation++;
    });
    await next.catchError((Object _) => <Bab>[]);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      const LampGlow(),
      SafeArea(
        child: RefreshIndicator(
          onRefresh: _reload,
          child: CustomScrollView(slivers: [
            const SliverToBoxAdapter(child: _Header()),
            SliverToBoxAdapter(child: AnnouncementCard(generation: _generation)),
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
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                  sliver: SliverList.separated(
                    itemCount: babs.length,
                    separatorBuilder: (context, i) => const SizedBox(height: 12),
                    itemBuilder: (context, i) => _BabCard(bab: babs[i]),
                  ),
                );
              },
            ),
          ]),
        ),
      ),
    ]);
  }
}

/// The wordmark with the lamp, the two round buttons, and the greeting.
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final appearance = AppScope.of(context).appearance;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.local_fire_department_outlined, size: 28, color: colors.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text('سُبُل',
                style: TextStyle(
                    fontFamily: kDisplayFont, fontSize: 26, fontWeight: FontWeight.w800, color: colors.ink, height: 1.3)),
          ),
          if (appearance != null) ...[
            AppearanceButton(appearance: appearance, style: squareIconButton(context)),
            const SizedBox(width: 8),
          ],
          if (AppScope.of(context).reminders?.supported ?? false)
            IconButton(
              tooltip: 'التذكيرات',
              style: squareIconButton(context),
              onPressed: () =>
                  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RemindersScreen())),
              icon: const Icon(Icons.notifications_none),
            ),
        ]),
        const SizedBox(height: 14),
        const Text('نورٌ لكل حال',
            style: TextStyle(fontFamily: kDisplayFont, fontSize: 28, fontWeight: FontWeight.w800, height: 1.4)),
        const SizedBox(height: 4),
        Text('اختر الباب الأقرب لحالك اليوم، وابدأ بمقطع قصير.',
            style: TextStyle(fontSize: 16, color: colors.muted, height: 1.6)),
      ]),
    );
  }
}

/// One bab: its name, who it is for, and how many clips, with the lamp's glowing edge on the start side.
class _BabCard extends StatelessWidget {
  const _BabCard({required this.bab});

  final Bab bab;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Card(
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => BabScreen(bab: bab))),
        child: Stack(children: [
          PositionedDirectional(
            start: 0,
            top: 18,
            bottom: 18,
            child: Container(
              width: 4,
              decoration: BoxDecoration(
                color: colors.accent,
                borderRadius: const BorderRadiusDirectional.horizontal(end: Radius.circular(4)),
                boxShadow: [BoxShadow(color: colors.accent, blurRadius: 14)],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 14, 16),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // The full name, on as many lines as it needs: names are what people choose by.
                  Text(bab.name,
                      style: const TextStyle(
                          fontFamily: kDisplayFont, fontSize: 18, fontWeight: FontWeight.w700, height: 1.5)),
                  if ((bab.description ?? '').isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(bab.description!, style: TextStyle(fontSize: 15, color: colors.muted, height: 1.55)),
                  ],
                  const SizedBox(height: 8),
                  Row(children: [
                    const GlowDot(),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(clipsLabel(bab.clipCount),
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: colors.primary)),
                    ),
                  ]),
                ]),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right, color: colors.muted), // mirrors in RTL: points to the start of reading
            ]),
          ),
        ]),
      ),
    );
  }
}
