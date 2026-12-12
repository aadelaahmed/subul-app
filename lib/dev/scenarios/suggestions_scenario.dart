import '../../models/models.dart';
import 'scenario.dart';

/// What a signed-in user does on the suggest tab: the form's checks, sending, and "my suggestions".
class SuggestionsScenario extends Scenario {
  const SuggestionsScenario();

  @override
  String get id => 'suggest';

  @override
  String get title => 'A user suggests clips: form checks, start time from the link, my suggestions';

  static const reason = 'This part explains the topic very clearly.';

  @override
  Future<void> run(ScenarioRun r) async {
    final admin = await r.signIn('Suggest Admin ${r.tag}', asAdmin: true);
    if (admin == null) return;
    final open = await r.step('Prepare: a published bab', () =>
        r.admin.createBab(slug: 'suggest-${r.tag}', name: 'Suggest ${r.tag}', published: true));
    final hidden = await r.step('Prepare: a hidden bab', () =>
        r.admin.createBab(slug: 'suggest-hidden-${r.tag}', name: 'Hidden ${r.tag}'));
    if (open == null || hidden == null) return;

    r.use(null);
    await r.expectError('Suggesting without signing in is 401', 401, () =>
        r.api.suggest(url: 'https://youtu.be/${r.videoId()}', babId: open.id, reason: reason));

    final user = await r.signIn('Suggest User ${r.tag}');
    if (user == null) return;
    final me = await r.step('Who am I', r.api.me, (m) => '${m.displayName}, ${m.role}');
    r.check('A new user is not an admin', me != null && !me.isAdmin, me?.role ?? '');

    final noReason = await r.step('Suggest without a reason (it is optional)',
        () => r.api.suggest(url: 'https://youtu.be/${r.videoId()}', babId: open.id), (s) => 'reason: ${s.reason ?? 'none'}');
    r.check('Sent with no reason', noReason != null && noReason.reason == null);
    await r.expectError('Something that is not a link is refused', 400,
        () => r.api.suggest(url: 'hello', babId: open.id, reason: reason));
    await r.expectError('A hidden bab cannot be chosen', 400,
        () => r.api.suggest(url: 'https://youtu.be/${r.videoId()}', babId: hidden.id, reason: reason));
    await r.expectError('An end before the start is refused', 400,
        () => r.api.suggest(url: 'https://youtu.be/${r.videoId()}', babId: open.id, reason: reason, startSec: 90, endSec: 30));

    final fromLink = await r.step('Suggest with the time in the link (&t=2m5s)', () => r.api.suggest(
        url: 'https://www.youtube.com/watch?v=${r.videoId()}&t=2m5s', babId: open.id, reason: reason),
        (s) => 'suggestion ${s.id}, ${s.status.name}, start ${s.startSec}s');
    r.check('The start comes from the link (125 s)', fromLink?.startSec == 125, 'startSec ${fromLink?.startSec}');
    r.check('It waits for review for about a week',
        fromLink != null && fromLink.expiresAt.difference(fromLink.createdAt).inDays >= 6, '${fromLink?.expiresAt}');

    final typed = await r.step('Suggest with times typed in (1:00–2:30)', () => r.api.suggest(
        url: 'https://youtu.be/${r.videoId()}?t=999', babId: open.id, reason: reason, startSec: 60, endSec: 150),
        (s) => 'start ${s.startSec}s, end ${s.endSec}s');
    r.check('Typed times win over the link', typed?.startSec == 60 && typed?.endSec == 150);

    final mine = await r.step('My suggestions', () => r.api.mySuggestions(), (p) => '${p.items.length} on the first page');
    final ids = mine?.items.map((s) => s.id).toList() ?? [];
    // Three were sent: without a reason, with the time in the link, with typed times (refused ones add none).
    r.check('All three are listed, newest first',
        ids.length == 3 && ids[0] == typed?.id && ids[1] == fromLink?.id && ids[2] == noReason?.id, ids.join(','));
    r.check('All are waiting, in the right bab',
        mine?.items.every((s) => s.status.name == 'pending' && s.babName == open.name) ?? false);

    // N17: a whole playlist (no times, long) with the user's own title for the clip.
    final playlist = await r.step('Suggest a whole playlist, with a title',
        () => r.api.suggest(url: 'https://www.youtube.com/playlist?list=PL${r.tag}', babId: open.id, startSec: 60,
            endSec: 300, title: 'Playlist ${r.tag}'),
        (s) => 'from ${s.startSec}, to ${s.endSec}, ${s.length?.name}, "${s.title}"');
    r.check('A playlist keeps no times and is long, with its title',
        playlist != null && playlist.startSec == null && playlist.endSec == null &&
            playlist.length == ClipLength.long && playlist.title == 'Playlist ${r.tag}' && playlist.isPlaylist);

    // N19: this phone gets the account's personal notifications; the token goes in the body, and only its owner removes it.
    await r.step('Personal notifications: register this phone', () =>
        r.api.registerPushDevice('scenario-phone-${r.tag}', 'android'));
    await r.expectError('A phone on an unknown platform is refused, naming platform', 400,
        () => r.api.registerPushDevice('scenario-phone-${r.tag}', 'web'),
        also: (e) => e.fieldErrors.containsKey('platform'));
    await r.step('Personal notifications: remove this phone', () =>
        r.api.unregisterPushDevice('scenario-phone-${r.tag}'));

    final other = await r.signIn('Suggest Other ${r.tag}');
    if (other != null) {
      final theirs = await r.step('Another user\'s list', () => r.api.mySuggestions(), (p) => '${p.items.length} items');
      r.check('Users only see their own suggestions', theirs?.items.isEmpty ?? false);
    }

    r.use(admin);
    await r.step('Clean up: hide the bab', () =>
        r.admin.updateBab(open.id, slug: open.slug, name: open.name, sortOrder: 0, published: false));
  }
}
