import '../../features/suggestions/suggested_clip.dart';
import '../../models/models.dart';
import 'scenario.dart';

/// The admin's review queue: suggestions grouped by video, accept as new, accept onto an existing
/// clip, reject with a note, and what the people who suggested see afterwards. Then (doc 39) the review list,
/// an edit while the admin has the suggestion open, and deleting the clip and the bab.
class ReviewScenario extends Scenario {
  const ReviewScenario();

  @override
  String get id => 'review';

  @override
  String get title => 'Admin reviews suggestions: grouping, accept, attach, reject, edits, deletes, what users see';

  static const reason = 'This part explains the topic very clearly.';

  @override
  Future<void> run(ScenarioRun r) async {
    final admin = await r.signIn('Review Admin ${r.tag}', asAdmin: true);
    if (admin == null) return;
    final bab = await r.step('Prepare: a published bab', () =>
        r.admin.createBab(slug: 'review-${r.tag}', name: 'Review ${r.tag}', published: true));
    if (bab == null) return;
    final shared = r.videoId();
    final known = r.videoId();
    final existing = await r.step('Prepare: a clip we already have', () => r.admin.createClip(length: ClipLength.long, 
        url: 'https://youtu.be/$known', title: 'Existing ${r.tag}', babIds: [bab.id]), (c) => 'clip ${c.clip.id}');
    if (existing == null) return;

    final aisha = await r.signIn('Review Aisha ${r.tag}');
    final s1 = await r.step('Aisha suggests video X (short link, t=30)', () =>
        r.api.suggest(url: 'https://youtu.be/$shared?t=30', babId: bab.id, reason: reason));
    final s3 = await r.step('Aisha suggests a video we already have', () =>
        r.api.suggest(url: 'https://youtu.be/$known', babId: bab.id, reason: reason));
    final omar = await r.signIn('Review Omar ${r.tag}');
    final s2 = await r.step('Omar suggests video X (long link)', () =>
        r.api.suggest(url: 'https://www.youtube.com/watch?v=$shared', babId: bab.id, reason: reason));
    final s4 = await r.step('Omar suggests another video', () =>
        r.api.suggest(url: 'https://youtu.be/${r.videoId()}', babId: bab.id, reason: reason));
    if (aisha == null || omar == null || s1 == null || s2 == null || s3 == null || s4 == null) return;

    await r.expectError('Users cannot open the review queue', 403, () => r.admin.reviewQueue());
    await r.expectError('Users cannot read the waiting count', 403, () => r.admin.pendingCount());

    r.use(admin);
    final waitingBefore = await r.step('Admin: waiting count (the badge)', r.admin.pendingCount, (n) => '$n waiting');
    r.check('The count includes the 4 new suggestions', (waitingBefore ?? 0) >= 4);
    final queue = await r.step('Admin: waiting suggestions', () => r.admin.reviewQueue(), (q) => '${q.length} videos');
    final groupX = queue?.where((g) => g.videoKey == 'youtube:$shared').firstOrNull;
    r.check('Both links of video X are one group of 2',
        groupX?.count == 2 && groupX!.items.map((s) => s.id).toSet().containsAll([s1.id, s2.id]), 'group: ${groupX?.count}');
    final groupKnown = queue?.where((g) => g.videoKey == 'youtube:$known').firstOrNull;
    r.check('The queue points out the clip we already have',
        groupKnown?.existingClips.any((c) => c.clipId == existing.clip.id) ?? false);

    final accepted = await r.step('Accept Aisha\'s as a new clip', () =>
        r.admin.accept(s1.id, title: 'Accepted ${r.tag}', length: ClipLength.long, note: 'Thank you'), (s) => 'clip ${s.clipId}');
    await r.expectError('Accepting the same suggestion twice is a conflict', 409,
        () => r.admin.accept(s1.id, title: 'Again'));
    await r.step('Accept Omar\'s onto the same new clip', () =>
        r.admin.accept(s2.id, existingClipId: accepted?.clipId), (s) => 'clip ${s.clipId}');
    await r.expectError('Attaching to a clip of another video is refused', 400,
        () => r.admin.accept(s3.id, existingClipId: accepted?.clipId));
    await r.step('Accept Aisha\'s other one onto the clip we already have', () =>
        r.admin.accept(s3.id, existingClipId: existing.clip.id), (s) => 'clip ${s.clipId}');
    await r.step('Reject Omar\'s other one with a note', () =>
        r.admin.reject(s4.id, note: 'Not about this topic ${r.tag}'), (s) => s.status.name);

    final waitingAfter = await r.step('Admin: waiting count after review', r.admin.pendingCount, (n) => '$n waiting');
    r.check('The badge went down by 4', waitingBefore != null && waitingAfter == waitingBefore - 4,
        'before $waitingBefore, after $waitingAfter');
    final after = await r.step('Admin: waiting suggestions after review', () => r.admin.reviewQueue());
    r.check('None of them is waiting any more',
        !(after?.any((g) => g.items.any((s) => [s1.id, s2.id, s3.id, s4.id].contains(s.id))) ?? true));
    final done = await r.step('Admin: accepted list', () => r.admin.reviewQueue(status: 'accepted'), (q) => '${q.length} videos');
    r.check('The accepted list has them', done?.any((g) => g.items.any((s) => s.id == s1.id)) ?? false);

    r.use(aisha);
    final aishaList = await r.step('Aisha: my suggestions', () => r.api.mySuggestions());
    final a1 = aishaList?.items.where((s) => s.id == s1.id).firstOrNull;
    final a3 = aishaList?.items.where((s) => s.id == s3.id).firstOrNull;
    r.check('Aisha sees "accepted" with the clip and the thank-you note',
        a1?.status.name == 'accepted' && a1?.clipId == accepted?.clipId && a1?.reviewNote == 'Thank you');
    r.check('Aisha\'s other one is accepted onto the existing clip', a3?.clipId == existing.clip.id);
    // «اقتراحاتي» opens an accepted suggestion's clip inside its bab (NEXT-TASKS N9), with the app's own finder.
    final inBab = await r.step('Aisha taps her accepted suggestion: its clip, found in its bab',
        () => findClipInBab(r.api, a1?.babId ?? bab.id, a1?.clipId ?? -1),
        (f) => f == null ? 'not found' : 'clip ${f.clips[f.index].id}, ${f.index + 1} of ${f.clips.length} in ${f.bab.name}');
    r.check('It opens inside the bab it was suggested for, at that clip',
        inBab?.bab.id == bab.id && inBab?.clips[inBab.index].id == accepted?.clipId);

    r.use(omar);
    final omarList = await r.step('Omar: my suggestions', () => r.api.mySuggestions());
    final o2 = omarList?.items.where((s) => s.id == s2.id).firstOrNull;
    final o4 = omarList?.items.where((s) => s.id == s4.id).firstOrNull;
    r.check('Omar sees "accepted" on the same clip as Aisha', o2?.status.name == 'accepted' && o2?.clipId == accepted?.clipId);
    r.check('Omar sees "rejected" with the reason', o4?.status.name == 'rejected' && (o4?.reviewNote?.startsWith('Not about') ?? false));

    r.use(null);
    final page = await r.step('Users: the bab now', () => r.api.babClips(bab.slug), (p) => '${p.items.length} clips');
    final clip = page?.items.where((c) => c.id == accepted?.clipId).firstOrNull;
    r.check('The accepted clip is public, starting at 30 s', clip?.startSec == 30, 'start ${clip?.startSec}');
    r.check('The bab has 2 clips (no duplicate for Omar\'s link)', page?.items.length == 2);

    // Doc 39 (N14): the list newest first, the user editing while the admin has it open, then deleting.
    r.use(aisha);
    final s5 = await r.step('Aisha suggests one more (to edit)', () =>
        r.api.suggest(url: 'https://youtu.be/${r.videoId()}', babId: bab.id, reason: reason, startSec: 60));
    if (s5 == null) return;
    r.use(admin);
    final list = await r.step('Admin: the review list', () => r.admin.reviewList(), (l) => '${l.length} waiting');
    r.check('One row per suggestion, newest first', list?.firstOrNull?.submission.id == s5.id,
        'first: ${list?.firstOrNull?.submission.id}');
    final opened = await r.step('Admin opens it', () => r.admin.reviewItem(s5.id), (i) => 'version ${i.submission.version}');
    r.use(aisha);
    final edited = await r.step('Aisha edits it while the admin has it open', () => r.api.editSuggestion(s5.id,
        url: s5.url, babId: bab.id, reason: 'A clearer reason ${r.tag}', startSec: 60, endSec: 240),
        (s) => 'version ${s.version}');
    r.check('The edit counts up the version and keeps the week', edited?.version == 2 &&
        edited?.expiresAt == s5.expiresAt, 'version ${edited?.version}');
    r.use(admin);
    await r.expectError('Deciding on the version the admin opened is refused', 409,
        () => r.admin.reject(s5.id, note: 'Old', version: opened?.submission.version ?? 1));
    final reopened = await r.step('Admin reloads it: the change is there', () => r.admin.reviewItem(s5.id),
        (i) => 'version ${i.submission.version}, ends ${i.submission.endSec}');
    r.check('The reloaded suggestion has the edit', reopened?.submission.endSec == 240);
    await r.step('Admin rejects the new version', () => r.admin.reject(s5.id, note: 'Thanks ${r.tag}', version: 2),
        (s) => s.status.name);
    r.use(aisha);
    await r.expectError('Aisha cannot edit it once reviewed', 409, () =>
        r.api.editSuggestion(s5.id, url: s5.url, babId: bab.id, reason: 'Too late'));

    r.use(admin);
    if (accepted?.clipId != null) {
      final gone = await r.step('Delete the clip an accepted suggestion became', () =>
          r.admin.deleteClips([accepted!.clipId!]), (n) => '$n deleted');
      r.check('One clip deleted', gone == 1);
    }
    final going = await r.step('Delete the bab: dry run', () => r.admin.deleteBabs([bab.id], dryRun: true),
        (d) => '${d.babs} bab, ${d.clips} clips would go');
    r.check('The dry run counts the clips only in this bab', going?.babs == 1 && going?.clips == 1,
        'babs ${going?.babs}, clips ${going?.clips}');
    await r.step('Delete the bab', () => r.admin.deleteBabs([bab.id]), (d) => '${d.babs} bab, ${d.clips} clips');
    r.use(aisha);
    final afterDelete = await r.step('Aisha: my suggestions after the deletes', () => r.api.mySuggestions());
    final b1 = afterDelete?.items.where((s) => s.id == s1.id).firstOrNull;
    r.check('Her accepted suggestion stays, says its clip is gone, and keeps the bab\'s name',
        b1 != null && b1.clipGone && b1.babId == null && b1.babName == bab.name,
        'clip ${b1?.clipId}, bab ${b1?.babId} ${b1?.babName}');
  }
}
