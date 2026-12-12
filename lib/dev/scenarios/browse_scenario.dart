import '../../models/models.dart';
import 'scenario.dart';

/// What any visitor does without an account: home, a bab page by page, a clip, and the 404s.
class BrowseScenario extends Scenario {
  const BrowseScenario();

  @override
  String get id => 'browse';

  @override
  String get title => 'Browsing without an account: abwab, paging, clips, not-found';

  @override
  Future<void> run(ScenarioRun r) async {
    final admin = await r.signIn('Browse Admin ${r.tag}', asAdmin: true);
    if (admin == null) return;
    final bab = await r.step('Prepare: a published bab', () =>
        r.admin.createBab(slug: 'browse-${r.tag}', name: 'Browse ${r.tag}', description: 'وصف للتجربة', published: true));
    if (bab == null) return;
    final ids = <int>[];
    for (final (i, start) in [(1, 30), (2, 95), (3, 3725)]) {
      final c = await r.step('Prepare: clip $i', () => r.admin.createClip(length: ClipLength.long, 
          url: 'https://youtu.be/${r.videoId()}', startSec: start, title: 'Browse clip $i ${r.tag}', babIds: [bab.id]));
      if (c != null) ids.add(c.clip.id);
    }

    r.use(null); // from here on: a visitor without an account
    final home = await r.step('Home: list abwab', r.api.babs, (l) => '${l.length} published');
    r.check('The new bab is listed with 3 clips',
        home?.any((b) => b.id == bab.id && b.clipCount == 3 && b.description == 'وصف للتجربة') ?? false);
    await r.step('Bab by its address', () => r.api.bab(bab.slug), (b) => b.name);

    final seen = <int>[];
    String? cursor;
    for (var page = 1; page <= 4; page++) {
      final p = await r.step('Bab clips, page $page (1 per page)', () => r.api.babClips(bab.slug, cursor: cursor, limit: 1),
          (p) => 'ids ${p.items.map((c) => c.id).join(',')}, more: ${p.hasMore}');
      if (p == null) break;
      seen.addAll(p.items.map((c) => c.id));
      cursor = p.nextCursor;
      if (!p.hasMore) break;
    }
    r.check('Paging returns every clip once, in order', seen.join(',') == ids.join(','), 'got ${seen.join(',')}');

    if (ids.length == 3) {
      final clip = await r.step('Clip detail', () => r.api.clip(ids[2]), (c) => '${c.title}, open ${c.openUrl}');
      r.check('Open link starts at the clip\'s time (1:02:05)', clip?.openUrl.contains('t=3725') ?? false, clip?.openUrl ?? '');
    }
    await r.step('Sources list', r.api.sources, (l) => '${l.length} sources');
    final reminders = await r.step('Reminder settings (no account)', r.api.reminders,
        (c) => 'daily ${c.daily.enabled ? 'on' : 'off'} at ${c.daily.hour}:${c.daily.minute}, bab ${c.daily.babSlug ?? 'a different one each day'}; '
            'suggest ${c.suggest.enabled ? 'on' : 'off'} on days ${c.suggest.days.join(',')}');
    r.check('Both reminders have their wording', reminders != null &&
        (!reminders.daily.enabled || reminders.daily.body.isNotEmpty) &&
        (!reminders.suggest.enabled || reminders.suggest.body.isNotEmpty));
    await r.expectError('Unknown clip is 404', 404, () => r.api.clip(999999999));
    await r.expectError('Unknown bab is 404', 404, () => r.api.babClips('no-such-bab-${r.tag}'));

    r.use(admin);
    await r.step('Clean up: hide the bab', () =>
        r.admin.updateBab(bab.id, slug: bab.slug, name: bab.name, sortOrder: 0, published: false));
  }
}
