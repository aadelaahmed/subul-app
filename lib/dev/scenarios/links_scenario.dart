import '../../models/models.dart';
import 'scenario.dart';

/// Links from every accepted site (audit P1-5), as users get them back: the link the app opens and
/// whether it lands on the clip's start (`opensAtStart`). Refused sites for admins and users, share
/// links of one video grouped in the review queue, and a source from creation to deletion.
class LinksScenario extends Scenario {
  const LinksScenario();

  @override
  String get id => 'links';

  @override
  String get title => 'Video links from every accepted site, refused sites, sources';

  @override
  Future<void> run(ScenarioRun r) async {
    final admin = await r.signIn('Links Admin ${r.tag}', asAdmin: true);
    if (admin == null) return;
    final bab = await r.step('Prepare: a published bab', () =>
        r.admin.createBab(slug: 'links-${r.tag}', name: 'Links ${r.tag}', published: true));
    if (bab == null) return;
    final source = await r.step('Create a source', () => r.admin.createSource(
        name: 'Links source ${r.tag}', url: 'https://www.youtube.com/@subul-${r.tag}', description: 'مصدر للتجربة'));

    // One clip per site, each starting at 1:30. Unique ids, so every run works on new videos.
    final n = DateTime.now().microsecondsSinceEpoch;
    final youTube = r.videoId(), music = r.videoId();
    final links = <String, String>{
      'YouTube': 'https://youtu.be/$youTube?si=share',
      'YouTube Music': 'https://music.youtube.com/watch?v=$music&feature=share',
      'SoundCloud': 'https://soundcloud.com/subul-${r.tag}/episode-1?utm_source=clipboard',
      'Facebook': 'https://web.facebook.com/watch/?v=$n&rdid=x',
      'Instagram': 'https://www.instagram.com/reels/C${r.tag}a/?igsh=x',
      'TikTok': 'https://www.tiktok.com/@subul/video/$n?_r=1',
      'Spotify': 'https://open.spotify.com/intl-ar/episode/${r.tag}Ep?si=x',
    };
    final clipIds = <String, int>{};
    for (final MapEntry(key: site, value: url) in links.entries) {
      final c = await r.step('Add a $site clip from 1:30', () => r.admin.createClip(length: ClipLength.long, 
          url: url, startSec: 90, title: '$site ${r.tag}', babIds: [bab.id],
          sourceId: site == 'YouTube' ? source?.id : null));
      if (c != null) clipIds[site] = c.clip.id;
    }

    await r.expectError('A Vimeo link is refused for a clip, on the link field', 400,
        () => r.admin.createClip(length: ClipLength.long, url: 'https://vimeo.com/$n', title: 'Vimeo ${r.tag}', babIds: [bab.id]),
        also: (e) => e.fieldErrors.containsKey('url'));
    await r.expectError('Fetching an unknown site is refused too', 400,
        () => r.admin.resolveVideo('https://example.com/talk-$n.mp4'),
        also: (e) => e.fieldErrors.containsKey('url'));

    // What users get back.
    r.use(null);
    final page = await r.step('Users: the bab\'s clips', () => r.api.babClips(bab.slug, limit: 20),
        (p) => '${p.items.length} clips');
    if (page != null) {
      Clip? of(String site) => page.items.where((c) => c.id == clipIds[site]).firstOrNull;
      void opens(String site, String expected, {required bool atStart}) {
        final c = of(site);
        r.check('$site opens ${atStart ? 'at 1:30' : 'from the beginning (the app says which minute)'}',
            c != null && c.openUrl == expected && c.opensAtStart == atStart,
            c == null ? 'missing' : '${c.openUrl} · opensAtStart ${c.opensAtStart}');
      }

      opens('YouTube', 'https://www.youtube.com/watch?v=$youTube&t=90s', atStart: true);
      opens('YouTube Music', 'https://www.youtube.com/watch?v=$music&t=90s', atStart: true);
      opens('SoundCloud', 'https://soundcloud.com/subul-${r.tag}/episode-1#t=1:30', atStart: true);
      opens('Facebook', 'https://facebook.com/watch?v=$n', atStart: false);
      opens('Instagram', 'https://instagram.com/reel/C${r.tag}a', atStart: false);
      opens('TikTok', 'https://tiktok.com/@subul/video/$n', atStart: false);
      opens('Spotify', 'https://open.spotify.com/episode/${r.tag}Ep', atStart: false);
      r.check('YouTube Music counts as YouTube', of('YouTube Music')?.video.platform == 'youtube',
          of('YouTube Music')?.video.platform ?? 'missing');
      r.check('The YouTube clip names its source', of('YouTube')?.source?.id == source?.id,
          of('YouTube')?.source?.name ?? 'no source');
    }

    // Users suggesting: a refused site, a short link, and two share forms of one reel.
    final aisha = await r.signIn('Aisha ${r.tag}');
    if (aisha == null) return;
    const reason = 'هذا الجزء يشرح الفكرة بوضوح وينفع من يبحث عنها';
    await r.expectError('Users cannot suggest a Vimeo link either', 400,
        () => r.api.suggest(url: 'https://vimeo.com/$n', babId: bab.id, reason: reason),
        also: (e) => e.fieldErrors.containsKey('url'));
    final short = await r.step('A Facebook short link (fb.watch) can be suggested',
        () => r.api.suggest(url: 'https://fb.watch/s${r.tag}/', babId: bab.id, reason: reason), (s) => s.url);
    final reel1 = await r.step('Aisha suggests a reel (profile share link)',
        () => r.api.suggest(url: 'https://www.instagram.com/some.user/reel/C${r.tag}b/?igsh=1', babId: bab.id, reason: reason));
    final omar = await r.signIn('Omar ${r.tag}');
    if (omar == null) return;
    final reel2 = await r.step('Omar suggests the same reel (reels link)',
        () => r.api.suggest(url: 'https://instagram.com/reels/C${r.tag}b', babId: bab.id, reason: reason));

    r.use(admin);
    final queue = await r.step('Admin: waiting suggestions', r.admin.reviewQueue, (q) => '${q.length} groups');
    final reelKey = 'other:https://instagram.com/reel/C${r.tag}b';
    final group = queue?.where((g) => g.videoKey == reelKey).firstOrNull;
    r.check('Both links of the reel are one group of 2', group?.count == 2, group == null ? 'no group $reelKey' : 'count ${group.count}');

    // Sources: clips by source, then deleting the source keeps the clip.
    if (source != null) {
      r.use(null);
      final bySource = await r.step('Users: clips of the source', () => r.api.sourceClips(source.id),
          (p) => '${p.items.length} clips');
      r.check('The source lists its clip', bySource?.items.any((c) => c.id == clipIds['YouTube']) ?? false);
      r.use(admin);
      await r.step('Delete the source', () => r.admin.deleteSource(source.id));
      r.use(null);
      if (clipIds['YouTube'] != null) {
        final after = await r.step('Users: the clip after its source was deleted', () => r.api.clip(clipIds['YouTube']!));
        r.check('The clip stays, without a source', after != null && after.source == null, after?.source?.name ?? '');
      }
    }

    // Clean up: no waiting suggestions left behind, bab hidden.
    r.use(admin);
    for (final s in [short, reel1, reel2]) {
      if (s != null) await r.step('Clean up: reject suggestion ${s.id}', () => r.admin.reject(s.id));
    }
    await r.step('Clean up: hide the bab', () =>
        r.admin.updateBab(bab.id, slug: bab.slug, name: bab.name, sortOrder: 0, published: false));
  }
}
