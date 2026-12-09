import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/home_shell.dart';
import '../../app/theme.dart';
import '../../models/models.dart';

/// The newest broadcast of the last week on the home screen (NEXT-TASKS N18): people who turned notifications off, or
/// whose phone has no Google services, still see it. «إخفاء» hides that one; the next broadcast shows again.
/// [generation]: the home screen's pull to refresh asks again.
class AnnouncementCard extends StatefulWidget {
  const AnnouncementCard({super.key, this.generation = 0});

  final int generation;

  static const hideLabel = 'إخفاء';
  static const watchLabel = 'شاهد المقطع';

  @override
  State<AnnouncementCard> createState() => _AnnouncementCardState();
}

class _AnnouncementCardState extends State<AnnouncementCard> {
  Announcement? _shown;
  int? _hidden;
  bool _asked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_asked) {
      _asked = true;
      _load();
    }
  }

  @override
  void didUpdateWidget(AnnouncementCard old) {
    super.didUpdateWidget(old);
    if (old.generation != widget.generation) _load();
  }

  Future<void> _load() async {
    final scope = AppScope.of(context);
    try {
      final latest = await scope.api.announcement();
      final hidden = await scope.broadcasts?.hiddenId();
      if (!mounted) return;
      setState(() {
        _shown = latest;
        _hidden = hidden ?? _hidden;
      });
    } catch (_) {
      // Offline or an older server: the abwab below say why if it matters.
    }
  }

  Future<void> _hide(int id) async {
    setState(() => _hidden = id);
    await AppScope.of(context).broadcasts?.hide(id);
  }

  @override
  Widget build(BuildContext context) {
    final a = _shown;
    if (a == null || a.id == _hidden) return const SizedBox.shrink();
    final colors = context.colors;
    final clipId = a.clipId;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.campaign_outlined, color: colors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(a.title,
                    style: const TextStyle(fontFamily: kDisplayFont, fontSize: 17, fontWeight: FontWeight.w800, height: 1.5)),
              ),
            ]),
            const SizedBox(height: 6),
            Text(a.body, style: TextStyle(color: colors.body, height: 1.6)),
            const SizedBox(height: 6),
            Wrap(alignment: WrapAlignment.end, spacing: 8, children: [
              TextButton(onPressed: () => _hide(a.id), child: const Text(AnnouncementCard.hideLabel)),
              if (clipId != null)
                FilledButton.icon(
                  onPressed: () => openBroadcastClip(context, clipId),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text(AnnouncementCard.watchLabel),
                ),
            ]),
          ]),
        ),
      ),
    );
  }
}
