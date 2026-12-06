import '../../models/models.dart';
import 'scenario.dart';

/// Short, medium or long: computed by the server from the clip's times (or the link: a Shorts link is
/// short), set by the admin while reviewing when the user gave no end time, switched by the admin, and the bab page
/// listing only one kind. End times are given so the result does not depend on a YouTube key.
class LengthScenario extends Scenario {
  const LengthScenario();

  @override
  String get id => 'length';

  @override
  String get title => 'Short, medium or long: computed from the times, picked by the admin when unknown, filtered in a bab';

  static const reason = 'This part explains the topic very clearly.';

  @override
  Future<void> run(ScenarioRun r) async {
    final bands = await r.step('The minutes for each kind (a server setting)', r.api.lengthBands,
        (b) => 'short under ${b.shortUnderMinutes} min, long over ${b.longOverMinutes} min');
    r.check('Long starts where short ends or later',
        bands != null && bands.shortUnderMinutes >= 1 && bands.longOverMinutes >= bands.shortUnderMinutes);
    final b = bands ?? LengthBands.defaults;
    final mediumEnd = 60 + (b.shortUnderMinutes + 1) * 60; // a little over the short limit
    final longEnd = (b.longOverMinutes + 5) * 60;

    final admin = await r.signIn('Length Admin ${r.tag}', asAdmin: true);
    if (admin == null) return;
    final bab = await r.step('Prepare: a published bab', () =>
        r.admin.createBab(slug: 'length-${r.tag}', name: 'Length ${r.tag}', published: true));
    if (bab == null) return;

    final shorts = await r.step('Add a Shorts link, no length given', () => r.admin.createClip(
        url: 'https://www.youtube.com/shorts/${r.videoId()}', title: 'Shorts ${r.tag}', babIds: [bab.id]),
        (c) => c.clip.length.name);
    r.check('A Shorts link is short', shorts?.clip.length == ClipLength.short);
    final medium = await r.step('Add a clip from 1:00 to just past the short limit', () => r.admin.createClip(
        url: 'https://youtu.be/${r.videoId()}', startSec: 60, endSec: mediumEnd, title: 'Medium ${r.tag}',
        babIds: [bab.id]), (c) => c.clip.length.name);
    r.check('Computed as medium', medium?.clip.length == ClipLength.medium);
    final long = await r.step('Add a clip longer than the long limit', () => r.admin.createClip(
        url: 'https://youtu.be/${r.videoId()}', endSec: longEnd, title: 'Long ${r.tag}', babIds: [bab.id]),
        (c) => c.clip.length.name);
    r.check('Computed as long', long?.clip.length == ClipLength.long);
    final picked = await r.step('Add a 90-second clip the admin calls long', () => r.admin.createClip(
        url: 'https://youtu.be/${r.videoId()}', endSec: 90, title: 'Picked ${r.tag}', length: ClipLength.long,
        babIds: [bab.id]), (c) => c.clip.length.name);
    r.check('The admin\'s pick wins', picked?.clip.length == ClipLength.long);
    await r.expectError('A Facebook video with no end time needs the admin to pick', 400,
        () => r.admin.createClip(url: 'https://fb.watch/L${r.tag}/', title: 'FB ${r.tag}', babIds: [bab.id]));
    if (shorts == null || medium == null || long == null || picked == null) return;

    final retimed = await r.step('Re-time the long clip to 2 minutes', () => r.admin.updateClip(long.clip.id,
        startSec: 0, endSec: 120, title: long.clip.title, published: true, babIds: [bab.id]), (c) => c.clip.length.name);
    r.check('New times: computed again (short)', retimed?.clip.length == ClipLength.short);
    final switched = await r.step('Switch: make the medium clip long', () =>
        r.admin.setClipLength(medium.clip.id, ClipLength.long), (c) => c.clip.length.name);
    r.check('The switch changed only the length',
        switched?.clip.length == ClipLength.long && switched?.clip.title == medium.clip.title);
    final kept = await r.step('Re-time it to 2 minutes', () => r.admin.updateClip(medium.clip.id,
        startSec: 0, endSec: 120, title: medium.clip.title, published: true, babIds: [bab.id]), (c) => c.clip.length.name);
    r.check('Picked by hand: the new times keep it', kept?.clip.length == ClipLength.long);

    r.use(null);
    final all = await r.step('Users: every clip of the bab', () => r.api.babClips(bab.slug),
        (p) => '${p.items.length} clips: ${p.bab.shortCount} short, ${p.bab.mediumCount} medium, ${p.bab.longCount} long');
    r.check('The bab counts 2 short, 0 medium, 2 long',
        all?.bab.shortCount == 2 && all?.bab.mediumCount == 0 && all?.bab.longCount == 2);
    final onlyShort = await r.step('Users: only the short ones', () => r.api.babClips(bab.slug, length: ClipLength.short),
        (p) => p.items.map((c) => c.id).join(','));
    r.check('The short ones, in the admin\'s order',
        onlyShort?.items.map((c) => c.id).join(',') == '${shorts.clip.id},${long.clip.id}');

    final user = await r.signIn('Length User ${r.tag}');
    if (user == null) return;
    final sent = await r.step('A user suggests 2 minutes of a video (no length to choose)', () => r.api.suggest(
        url: 'https://youtu.be/${r.videoId()}', babId: bab.id, reason: reason, endSec: 120),
        (s) => s.length?.name ?? 'unknown');
    r.check('The server computed short', sent?.length == ClipLength.short);
    final unknown = await r.step('A user suggests a Facebook video with no end time', () => r.api.suggest(
        url: 'https://fb.watch/M${r.tag}/', babId: bab.id, reason: reason),
        (s) => s.length?.name ?? 'unknown');
    r.check('Its length is unknown, for the admin to pick', unknown != null && unknown.length == null);
    if (sent == null || unknown == null) return;

    r.use(admin);
    final accepted = await r.step('Admin accepts the 2-minute one without picking', () =>
        r.admin.accept(sent.id, title: 'Accepted ${r.tag}'), (s) => 'clip ${s.clipId}');
    if (accepted?.clipId != null) {
      final clip = await r.step('The new clip', () => r.admin.clip(accepted!.clipId!), (c) => c.clip.length.name);
      r.check('Short, as computed', clip?.clip.length == ClipLength.short);
    }
    await r.expectError('Accepting the unknown one without a length is refused', 400,
        () => r.admin.accept(unknown.id, title: 'FB ${r.tag}'));
    final timed = await r.step('Admin watches it and sets the end at 20:00', () =>
        r.admin.accept(unknown.id, title: 'FB ${r.tag}', endSec: 20 * 60), (s) => 'clip ${s.clipId}');
    if (timed?.clipId != null) {
      final clip = await r.step('That clip', () => r.admin.clip(timed!.clipId!), (c) => c.clip.length.name);
      r.check('Medium, computed from the end time the admin set', clip?.clip.length == ClipLength.medium);
    }

    await r.step('Clean up: hide the bab', () =>
        r.admin.updateBab(bab.id, slug: bab.slug, name: bab.name, sortOrder: bab.sortOrder, published: false));
  }
}
