import '../../models/models.dart';
import 'scenario.dart';

/// Short or long: the guess for a new clip, the user's choice on a suggestion, the admin's switch, and
/// the bab page listing only one kind.
class LengthScenario extends Scenario {
  const LengthScenario();

  @override
  String get id => 'length';

  @override
  String get title => 'Short or long: guessed, chosen when suggesting, switched by the admin, filtered in a bab';

  static const reason = 'This part explains the topic very clearly.';

  @override
  Future<void> run(ScenarioRun r) async {
    final admin = await r.signIn('Length Admin ${r.tag}', asAdmin: true);
    if (admin == null) return;
    final bab = await r.step('Prepare: a published bab', () =>
        r.admin.createBab(slug: 'length-${r.tag}', name: 'Length ${r.tag}', published: true));
    if (bab == null) return;

    final shortLink = await r.step('A Shorts link with no choice is guessed short', () => r.admin.createClip(
        url: 'https://www.youtube.com/shorts/${r.videoId()}', title: 'Shorts ${r.tag}', babIds: [bab.id]),
        (c) => c.clip.length.name);
    r.check('Shorts link: short', shortLink?.clip.length == ClipLength.short);
    final byTimes = await r.step('Times of 1:30 with no choice are guessed short', () => r.admin.createClip(
        url: 'https://youtu.be/${r.videoId()}', startSec: 60, endSec: 150, title: 'Times ${r.tag}', babIds: [bab.id]),
        (c) => c.clip.length.name);
    r.check('90 seconds: short', byTimes?.clip.length == ClipLength.short);
    final chosen = await r.step('The admin\'s choice wins over the guess', () => r.admin.createClip(
        url: 'https://youtu.be/${r.videoId()}', endSec: 90, title: 'Chosen ${r.tag}', length: ClipLength.long,
        babIds: [bab.id]), (c) => c.clip.length.name);
    r.check('Chosen long stays long', chosen?.clip.length == ClipLength.long);
    if (shortLink == null || byTimes == null || chosen == null) return;

    final switched = await r.step('Switch: make the times clip long', () =>
        r.admin.setClipLength(byTimes.clip.id, ClipLength.long), (c) => c.clip.length.name);
    r.check('The switch changed only the length',
        switched?.clip.length == ClipLength.long && switched?.clip.title == byTimes.clip.title);

    r.use(null);
    final all = await r.step('Users: every clip of the bab', () => r.api.babClips(bab.slug),
        (p) => '${p.items.length} clips, ${p.bab.shortCount} short, ${p.bab.longCount} long');
    r.check('The bab counts 1 short and 2 long', all?.bab.shortCount == 1 && all?.bab.longCount == 2,
        '${all?.bab.shortCount} / ${all?.bab.longCount}');
    final onlyShort = await r.step('Users: only the short ones', () => r.api.babClips(bab.slug, length: ClipLength.short),
        (p) => p.items.map((c) => c.id).join(','));
    r.check('Only the Shorts clip is short', onlyShort?.items.map((c) => c.id).join(',') == '${shortLink.clip.id}');
    final onlyLong = await r.step('Users: only the long ones', () => r.api.babClips(bab.slug, length: ClipLength.long),
        (p) => p.items.map((c) => c.id).join(','));
    r.check('The long ones keep the admin\'s order',
        onlyLong?.items.map((c) => c.id).join(',') == '${byTimes.clip.id},${chosen.clip.id}');

    final user = await r.signIn('Length User ${r.tag}');
    if (user == null) return;
    final sent = await r.step('A user suggests a clip and says it is short', () => r.api.suggest(
        url: 'https://youtu.be/${r.videoId()}', babId: bab.id, reason: reason, length: ClipLength.short),
        (s) => s.length?.name ?? 'none');
    r.check('The suggestion keeps the user\'s choice', sent?.length == ClipLength.short);
    final guessed = await r.step('A Reel without a choice is guessed short', () => r.api.suggest(
        url: 'https://www.instagram.com/reel/C${r.tag}len/', babId: bab.id, reason: reason),
        (s) => s.length?.name ?? 'none');
    r.check('Reel: short', guessed?.length == ClipLength.short);
    if (sent == null) return;

    r.use(admin);
    final accepted = await r.step('Admin accepts it as long', () =>
        r.admin.accept(sent.id, title: 'Accepted ${r.tag}', length: ClipLength.long), (s) => 'clip ${s.clipId}');
    if (accepted?.clipId != null) {
      final clip = await r.step('The new clip', () => r.admin.clip(accepted!.clipId!), (c) => c.clip.length.name);
      r.check('The admin\'s correction wins', clip?.clip.length == ClipLength.long);
    }

    await r.step('Clean up: hide the bab', () =>
        r.admin.updateBab(bab.id, slug: bab.slug, name: bab.name, sortOrder: bab.sortOrder, published: false));
  }
}
