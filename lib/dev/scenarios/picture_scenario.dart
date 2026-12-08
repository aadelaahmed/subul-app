import 'scenario.dart';

/// A 2x2 PNG, sent as a clip's own picture (doc 38).
const _png = <int>[137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 2, 0, 0, 0, 2, 8, 2, 0, 0, 0,
  253, 212, 154, 115, 0, 0, 0, 17, 73, 68, 65, 84, 120, 156, 99, 144, 179, 239, 146, 179, 239, 98, 128, 80, 0, 23, 162,
  3, 157, 221, 112, 178, 163, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130];

/// «استخدم صورة الفيديو» (doc 33): a clip shows its link's picture unless the admin switches it off; users then get
/// no picture (the app shows Subul's own), while the admin keeps it to show beside the switch. Set when adding a
/// clip, in the editor, and when accepting a suggestion. And a clip's own picture (doc 38): the admin uploads one,
/// users see it before any other, the server serves it as a JPEG it made, and it can be taken away.
class PictureScenario extends Scenario {
  const PictureScenario();

  @override
  String get id => 'pictures';

  @override
  String get title => 'Pictures: the link picture switch, and a clip\'s own picture kept on the server';

  @override
  Future<void> run(ScenarioRun r) async {
    final admin = await r.signIn('Picture Admin ${r.tag}', asAdmin: true);
    if (admin == null) return;
    final bab = await r.step('Prepare: a published bab', () =>
        r.admin.createBab(slug: 'pictures-${r.tag}', name: 'Pictures ${r.tag}', published: true));
    if (bab == null) return;

    final on = await r.step('Add a YouTube clip (switch left as it is)', () => r.admin.createClip(
        url: 'https://youtu.be/${r.videoId()}', title: 'With picture ${r.tag}', endSec: 60, babIds: [bab.id]));
    r.check('It shows its link\'s picture by default', on != null && on.clip.useVideoPicture && on.clip.picture != null,
        on?.clip.picture ?? 'missing');
    final off = await r.step('Add a YouTube clip with the switch off', () => r.admin.createClip(
        url: 'https://youtu.be/${r.videoId()}', title: 'Subul picture ${r.tag}', endSec: 60, babIds: [bab.id],
        useVideoPicture: false));
    r.check('The admin still has its picture, to show beside the switch',
        off != null && !off.clip.useVideoPicture && off.clip.video.thumbnailUrl != null,
        off == null ? 'missing' : '${off.clip.useVideoPicture} · ${off.clip.video.thumbnailUrl}');
    if (on == null || off == null) return;

    r.use(null);
    var page = await r.step('Users: the bab\'s clips', () => r.api.babClips(bab.slug), (p) => '${p.items.length} clips');
    String? pictureOf(int id) => page?.items.where((c) => c.id == id).firstOrNull?.video.thumbnailUrl;
    r.check('Users see the first clip\'s picture', pictureOf(on.clip.id) != null, pictureOf(on.clip.id) ?? 'none');
    r.check('Users get no picture for the second (the app shows Subul\'s own)', pictureOf(off.clip.id) == null,
        pictureOf(off.clip.id) ?? 'none');
    final single = await r.step('Users: the second clip on its own', () => r.api.clip(off.clip.id));
    r.check('Its own page agrees', single != null && single.video.thumbnailUrl == null && !single.useVideoPicture,
        single?.video.thumbnailUrl ?? 'none');

    r.use(admin);
    await r.step('Editor: turn the switch back on', () => r.admin.updateClip(off.clip.id, startSec: 0, endSec: 60,
        title: 'Subul picture ${r.tag}', published: true, babIds: [bab.id], useVideoPicture: true));
    r.use(null);
    page = await r.step('Users: the bab\'s clips again', () => r.api.babClips(bab.slug), (p) => '${p.items.length} clips');
    r.check('Now users see its picture', pictureOf(off.clip.id) != null, pictureOf(off.clip.id) ?? 'none');

    final user = await r.signIn('Picture User ${r.tag}');
    if (user == null) return;
    final suggestion = await r.step('A user suggests a YouTube link',
        () => r.api.suggest(url: 'https://youtu.be/${r.videoId()}', babId: bab.id, endSec: 60));
    if (suggestion == null) return;
    r.use(admin);
    final accepted = await r.step('Admin accepts it with the switch off',
        () => r.admin.accept(suggestion.id, title: 'Accepted ${r.tag}', useVideoPicture: false));
    if (accepted?.clipId != null) {
      r.use(null);
      final clip = await r.step('Users: the accepted clip', () => r.api.clip(accepted!.clipId!));
      r.check('It shows Subul\'s picture', clip != null && clip.video.thumbnailUrl == null,
          clip?.video.thumbnailUrl ?? 'none');
    }

    // ---- A clip's own picture (doc 38) ----
    r.use(admin);
    final tiktok = await r.step('Add a TikTok clip (its site gives no picture)', () => r.admin.createClip(
        url: 'https://www.tiktok.com/@subul/video/7${r.tag.hashCode.abs() % 1000000000}', title: 'TikTok ${r.tag}',
        babIds: [bab.id]));
    if (tiktok != null) {
      final withPicture = await r.step('Give it its own picture (a PNG file as the body)',
          () => r.admin.setClipPicture(tiktok.clip.id, _png, 'image/png'), (c) => c.clip.ownPicture ?? 'none');
      final path = withPicture?.clip.ownPicture;
      r.check('The clip carries a path to its picture on the server',
          path != null && RegExp(r'^/api/v1/clips/\d+/picture\?v=\d+$').hasMatch(path), path ?? 'none');
      r.use(null);
      final seen = await r.step('Users: the clip', () => r.api.clip(tiktok.clip.id));
      r.check('Users get its own picture first', seen != null && seen.picture == path, seen?.picture ?? 'none');
      if (path != null) {
        final bytes = await r.step('Load the picture', () => r.client.getBytes(path), (b) => '${b.length} bytes');
        r.check('It is a JPEG the server made (not the PNG sent)',
            bytes != null && bytes.length > 2 && bytes[0] == 0xFF && bytes[1] == 0xD8,
            bytes == null ? 'none' : '${bytes.take(2)}');
      }
      r.use(admin);
      await r.step('Take the picture away', () => r.admin.removeClipPicture(tiktok.clip.id));
      r.use(null);
      final after = await r.step('Users: the clip again', () => r.api.clip(tiktok.clip.id));
      r.check('No own picture any more', after != null && after.ownPicture == null, after?.ownPicture ?? 'none');
      r.use(admin);
      await r.step('Clean up: delete the TikTok clip', () => r.admin.deleteClip(tiktok.clip.id));
    }

    r.use(admin);
    await r.step('Clean up: hide the bab', () =>
        r.admin.updateBab(bab.id, slug: bab.slug, name: bab.name, sortOrder: 0, published: false));
  }
}
