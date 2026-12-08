import 'scenario.dart';

/// «استخدم صورة الفيديو» (doc 33): a clip shows its link's picture unless the admin switches it off; users then get
/// no picture (the app shows Subul's own), while the admin keeps it to show beside the switch. Set when adding a
/// clip, in the editor, and when accepting a suggestion.
class PictureScenario extends Scenario {
  const PictureScenario();

  @override
  String get id => 'pictures';

  @override
  String get title => 'The video picture switch: users see the link\'s picture or Subul\'s own';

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

    r.use(admin);
    await r.step('Clean up: hide the bab', () =>
        r.admin.updateBab(bab.id, slug: bab.slug, name: bab.name, sortOrder: 0, published: false));
  }
}
