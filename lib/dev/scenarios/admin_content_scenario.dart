import '../../models/models.dart';
import 'scenario.dart';

/// The admin dashboard cycle: a hidden bab, its items, their order, publishing, editing, hiding, deleting.
class AdminContentScenario extends Scenario {
  const AdminContentScenario();

  @override
  String get id => 'admin';

  @override
  String get title => 'Admin dashboard: abwab and items from creation to what users see';

  @override
  Future<void> run(ScenarioRun r) async {
    final admin = await r.signIn('Content Admin ${r.tag}', asAdmin: true);
    if (admin == null) return;

    await r.expectError('A bad bab address is refused, naming the field', 400,
        () => r.admin.createBab(slug: 'Bad Slug', name: 'x'), also: (e) => e.fieldErrors.containsKey('slug'));
    final bab = await r.step('Create a hidden bab', () => r.admin.createBab(slug: 'admin-${r.tag}', name: 'Admin ${r.tag}'),
        (b) => 'id ${b.id}, published ${b.published}');
    if (bab == null) return;
    await r.expectError('The same address twice is a conflict', 409,
        () => r.admin.createBab(slug: 'admin-${r.tag}', name: 'Again'));

    r.use(null);
    final before = await r.step('Users: abwab list', r.api.babs, (l) => '${l.length} published');
    r.check('Users do not see the hidden bab', !(before?.any((b) => b.id == bab.id) ?? true));
    await r.expectError('Users get 404 for the hidden bab', 404, () => r.api.babClips(bab.slug));
    r.use(admin);

    final a = await r.step('Add item A (start from the link, t=75)', () => r.admin.createClip(length: ClipLength.long, 
        url: 'https://youtu.be/${r.videoId()}?t=75', title: 'Item A ${r.tag}', babIds: [bab.id]),
        (c) => 'clip ${c.clip.id} at ${c.clip.startSec}s');
    r.check('Item A starts at 75 s', a?.clip.startSec == 75, 'startSec ${a?.clip.startSec}');
    final b = await r.step('Add item B (times typed in, 10:00–15:00)', () => r.admin.createClip(length: ClipLength.long, 
        url: 'https://www.youtube.com/watch?v=${r.videoId()}', startSec: 600, endSec: 900,
        title: 'Item B ${r.tag}', babIds: [bab.id]), (c) => 'clip ${c.clip.id}');
    final c = await r.step('Add item C', () => r.admin.createClip(length: ClipLength.long, 
        url: 'https://youtu.be/${r.videoId()}', title: 'Item C ${r.tag}', babIds: [bab.id]), (c) => 'clip ${c.clip.id}');
    if (a == null || b == null || c == null) return;
    await r.expectError('An end before the start is refused', 400, () => r.admin.createClip(length: ClipLength.long, 
        url: 'https://youtu.be/${r.videoId()}', startSec: 100, endSec: 50, title: 'Bad', babIds: [bab.id]));

    final ids = [a.clip.id, b.clip.id, c.clip.id];
    final listed = await r.step('Dashboard: items of the bab', () => r.admin.babClips(bab.id),
        (l) => l.map((x) => x.clip.id).join(','));
    r.check('Items are in the order they were added', listed?.map((x) => x.clip.id).join(',') == ids.join(','));

    final order = [c.clip.id, a.clip.id, b.clip.id];
    await r.step('Drag: C, A, B', () => r.admin.reorderBabClips(bab.id, order), (l) => l.map((x) => x.clip.id).join(','));
    await r.expectError('A reorder that leaves an item out is refused', 400,
        () => r.admin.reorderBabClips(bab.id, [c.clip.id, a.clip.id]));
    await r.step('Publish the bab', () =>
        r.admin.updateBab(bab.id, slug: bab.slug, name: bab.name, sortOrder: 0, published: true), (x) => 'published ${x.published}');

    r.use(null);
    final page = await r.step('Users: items of the bab', () => r.api.babClips(bab.slug), (p) => p.items.map((x) => x.id).join(','));
    r.check('Users see the admin\'s order (C, A, B)', page?.items.map((x) => x.id).join(',') == order.join(','));
    final home = await r.step('Users: abwab list', r.api.babs);
    r.check('Users see the bab with 3 clips', home?.any((x) => x.id == bab.id && x.clipCount == 3) ?? false);
    r.use(admin);

    // The show/hide switch: only visibility changes, and the clip comes back in its place.
    await r.step('Switch: hide item C', () => r.admin.setClipPublished(c.clip.id, false), (x) => 'published ${x.published}');
    r.use(null);
    final hidden = await r.step('Users: items with C hidden', () => r.api.babClips(bab.slug),
        (p) => '${p.items.map((x) => x.id).join(',')}; count ${p.bab.clipCount}');
    r.check('Users no longer see C; the count says 2',
        hidden?.items.map((x) => x.id).join(',') == [a.clip.id, b.clip.id].join(',') && hidden?.bab.clipCount == 2);
    await r.expectError('Users get 404 for the hidden clip', 404, () => r.api.clip(c.clip.id));
    r.use(admin);
    await r.step('Switch: show item C again', () => r.admin.setClipPublished(c.clip.id, true), (x) => 'published ${x.published}');
    r.use(null);
    final shown = await r.step('Users: items with C shown', () => r.api.babClips(bab.slug), (p) => p.items.map((x) => x.id).join(','));
    r.check('C is back in its place (C, A, B)', shown?.items.map((x) => x.id).join(',') == order.join(','));
    r.use(admin);

    await r.step('Edit item A: new title, hidden', () => r.admin.updateClip(a.clip.id,
        startSec: 75, title: 'Item A renamed ${r.tag}', published: false, babIds: [bab.id]), (x) => 'published ${x.published}');
    await r.step('Edit item C: new title', () => r.admin.updateClip(c.clip.id,
        startSec: 0, title: 'Item C renamed ${r.tag}', published: true, babIds: [bab.id]));
    await r.step('Delete item B', () => r.admin.deleteClip(b.clip.id));

    r.use(null);
    final after = await r.step('Users: items after the edits', () => r.api.babClips(bab.slug),
        (p) => p.items.map((x) => '${x.id}:${x.title}').join(', '));
    r.check('Only item C is left for users, with its new title',
        after?.items.length == 1 && after?.items.first.id == c.clip.id && after!.items.first.title.startsWith('Item C renamed'));
    await r.expectError('The deleted item is gone', 404, () => r.api.clip(b.clip.id));
    await r.expectError('The hidden item is not served', 404, () => r.api.clip(a.clip.id));

    r.use(admin);
    final dashboard = await r.step('Dashboard: the bab\'s item count', r.admin.babs);
    r.check('Dashboard counts 1 published item', dashboard?.any((x) => x.id == bab.id && x.clipCount == 1) ?? false);

    // The admin's search (NEXT-TASKS N8): hidden ones too, Arabic or not, and a pasted link.
    final found = await r.step('Search: the hidden item by part of its title', () => r.admin.search('renamed ${r.tag} item a'),
        (s) => '${s.clipsTotal} clips: ${s.clips.map((h) => '${h.clip.id}${h.published ? '' : ' (hidden)'}').join(', ')}');
    r.check('It finds item A, marked hidden, in its bab',
        found?.clips.any((h) => h.clip.id == a.clip.id && !h.published && h.babs.any((x) => x.id == bab.id)) ?? false);
    final byBab = await r.step('Search: the bab by its name', () => r.admin.search('Admin ${r.tag}'),
        (s) => '${s.abwabTotal} abwab');
    r.check('It finds the bab', byBab?.abwab.any((x) => x.id == bab.id) ?? false);
    await r.expectError('A blank search is refused, naming q', 400, () => r.admin.search('   '),
        also: (e) => e.fieldErrors.containsKey('q'));
    // A broadcast to every user (NEXT-TASKS N18): saved and shown on the home screen; pushed only where Firebase is set
    // up (the scenario backend has no key, so it says why). It opens item C, shown to users.
    final sent = await r.step('Broadcast: an important clip, to everyone',
        () => r.admin.sendBroadcast(title: 'Broadcast ${r.tag}', body: 'Watch item C', clipId: c.clip.id),
        (b) => 'pushed ${b.pushed}${b.pushError == null ? '' : ': ${b.pushError}'}');
    r.check('It is saved, opening item C', sent != null && sent.clipId == c.clip.id);
    r.use(null);
    final notice = await r.step('Users: the home screen\'s announcement', r.api.announcement,
        (a) => a == null ? 'none' : '${a.title} (clip ${a.clipId})');
    r.check('Everyone sees it, with its clip', notice?.id == sent?.id && notice?.clipId == c.clip.id);
    await r.expectError('Users cannot send a broadcast', 401,
        () => r.admin.sendBroadcast(title: 'x', body: 'y'));
    r.use(admin);
    await r.expectError('A broadcast pointing at a hidden clip is refused, naming clipId', 400,
        () => r.admin.sendBroadcast(title: 'x', body: 'y', clipId: a.clip.id),
        also: (e) => e.fieldErrors.containsKey('clipId'));
    await r.step('Clean up: hide the bab', () =>
        r.admin.updateBab(bab.id, slug: bab.slug, name: bab.name, sortOrder: 0, published: false));
  }
}
