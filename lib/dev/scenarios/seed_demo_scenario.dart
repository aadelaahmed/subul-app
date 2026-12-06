import '../../models/models.dart';
import 'scenario.dart';

/// Fills an empty dev backend with demo content to click through: four published abwab with clips,
/// one hidden bab (only the dashboard shows it), and a few waiting suggestions for the review screen.
/// Safe to run again: abwab that already exist are left as they are.
///
/// The video ids are made up, so thumbnails and "open in YouTube" will not show a real video.
/// Everything is marked [تجريبي] so it is never mistaken for real content.
class SeedDemoScenario extends Scenario {
  const SeedDemoScenario();

  @override
  String get id => 'seed';

  @override
  String get title => 'Demo data for trying the app by hand';

  static const _babs = [
    ('demo-sabr', 'الصبر', 'دروس عن الصبر عند البلاء وعلى الطاعة', true,
        ['معنى الصبر في القرآن', 'أنواع الصبر الثلاثة', 'قصص الصابرين', 'الصبر والرضا']),
    ('demo-salah', 'الصلاة', 'الخشوع وأحكام الصلاة وأثرها في الحياة', true,
        ['كيف تخشع في صلاتك', 'أخطاء شائعة في الصلاة', 'صلاة الفجر']),
    ('demo-birr', 'بر الوالدين', 'فضل بر الوالدين وصوره بعد حياتهما', true,
        ['فضل بر الوالدين', 'البر بعد الوفاة']),
    ('demo-akhlaq', 'الأخلاق', 'حسن الخلق في البيت والعمل', true,
        ['الحلم والأناة', 'الصدق', 'حفظ اللسان', 'التواضع', 'الوفاء بالوعد']),
    ('demo-draft', 'باب قيد الإعداد', 'باب مخفي: يظهر في لوحة التحكم فقط', false, ['مقطع أول للمراجعة']),
  ];

  @override
  Future<void> run(ScenarioRun r) async {
    final admin = await r.signIn('Demo Admin', asAdmin: true);
    if (admin == null) return;
    final existing = await r.step('Existing abwab', r.admin.babs, (l) => '${l.length} in the dashboard');
    if (existing == null) return;
    final bySlug = {for (final b in existing) b.slug: b};

    var order = 1;
    var madeNew = false;
    final created = <int>[];
    for (final (slug, name, description, published, clips) in _babs) {
      final have = bySlug[slug];
      if (have != null) {
        r.check('$name: already there', true, '${have.clipCount} published clips');
        if (published) created.add(have.id);
        order++;
        continue;
      }
      final bab = await r.step('$name: create', () => r.admin.createBab(
          slug: slug, name: name, description: '$description [تجريبي]', sortOrder: order++, published: published),
          (b) => 'id ${b.id}');
      if (bab == null) continue;
      madeNew = true;
      if (published) created.add(bab.id);
      var start = 45;
      for (final title in clips) {
        await r.step('$name: add "$title"', () => r.admin.createClip(length: ClipLength.long, 
            url: 'https://youtu.be/${r.videoId()}', startSec: start, endSec: start + 420,
            title: '$title [تجريبي]', summary: 'مقطع تجريبي لتجربة التطبيق.', babIds: [bab.id]));
        start += 300;
      }
    }

    // Suggestions only on the first run, so running seed again does not pile them up.
    if (!madeNew || created.isEmpty) {
      r.check('Waiting suggestions: left as they are', true, 'demo data was already there');
      return;
    }
    final user = await r.signIn('Demo User');
    if (user == null) return;
    final video = r.videoId();
    await r.step('Suggestion waiting for review', () => r.api.suggest(
        url: 'https://youtu.be/$video?t=95', babId: created.first,
        reason: 'شرح واضح جدًا لمعنى الصبر، أنصح بإضافته [تجريبي]'));
    final other = await r.signIn('Demo User 2');
    if (other == null) return;
    await r.step('Same video from another user (grouped)', () => r.api.suggest(
        url: 'https://www.youtube.com/watch?v=$video', babId: created.first,
        reason: 'هذا الجزء من الحلقة مؤثر ومفيد [تجريبي]'));
    await r.step('A third suggestion', () => r.api.suggest(
        url: 'https://youtu.be/${r.videoId()}', babId: created.last, startSec: 30, endSec: 400,
        reason: 'مقطع قصير عن الصدق مناسب للباب [تجريبي]'));
  }
}
