# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

## Users

Two primary audiences, equally important:

- People in a situation: Arabic-speaking Muslims who want a short, trusted clip for what they are going through right now (each bab is described by a situation, e.g. «للي وقع في ذنب وعايز يرجع لربنا»).
- Learners: people who want to go deeper into a topic and move from a clip into the fuller lesson.

Secondary: the admins (the founders) who curate abwab and clips and review what users suggest; users who suggest clips they found useful.

## Product Purpose

Subul organizes short segments of Islamic lessons and podcasts into abwab (topics framed by a need or situation). Each clip points to the exact minute of a video or episode on YouTube, Facebook, Instagram, TikTok, SoundCloud or Spotify; the app does not host media. Users browse without an account; signing in with Google lets them suggest clips, which admins review before anything is published.

Success measures are not defined yet.

## Positioning

Content is organized by the situation a person is in rather than by speaker or series, every clip starts at the moment that answers it, and nothing is published without review.

## Operating Context

- Browsing: home list of abwab → a bab's clips in a set order → a clip, which opens the source app at the right minute; "next clip" moves through the bab.
- Contributing: a signed-in user suggests a clip (link, start and end time, why it helps); they see its status in their account (pending, accepted, rejected).
- Reminders (opt-in): a daily clip from the bab «تزكية النفس», and a reminder to suggest a clip on chosen days.
- Admins: dashboard of abwab, add and edit clips, order them, show or hide one clip at any time, publish abwab, review the suggestion queue (with a waiting-count badge), manage sources, import rows from Google Sheets.
- Content is reviewed with a student of knowledge before it is published.

## Capabilities and Constraints

- One Flutter codebase for Android, iOS and the web; Material components today; layouts already adapt to phone, tablet and wide web widths.
- Android is the first store release; iOS needs a Mac and Apple developer account (later).
- Admin web pages are planned; whether they reuse the Flutter app on the web or are a separate React/Angular front end is undecided.
- Backend: Spring Boot API with PostgreSQL; production hosting is set up later with the team.
- Arabic is the main language; the app is right-to-left first.
- Free; no ads; no tracking.
- Account deletion is available in the app and on the web (`/delete-account`); privacy policy at `/privacy`.
- The visual design is 13 «الرواق» (Riwaq), chosen by the owner on 8 Dec 2026 (handoff doc 37): arches with a star in
  each crown, a band of turquoise star tiles, lapis and stone by day, deep lapis and lantern amber at night, El Messiri
  and Tajawal. Tokens in `lib/app/theme.dart`. The design before it, 9 «السراج», is parked on the `design/siraj` branch.

## Brand Commitments

- Current name «سُبُل» (Subul). The owner has said the name may change; treat it as the working name.
- Voice: Arabic in the Egyptian dialect for everyday copy (e.g. the bab descriptions), respectful and plain.
- Nothing presents unreviewed religious content as approved.

## Evidence on Hand

- The first ten abwab with names and situation descriptions: `subul-backend/src/main/resources/db/migration/V2__seed_abwab.sql` (التوبة، الصبر، التوكل واليقين، الرجاء وحسن الظن بالله، الإخلاص والنية، الاستقامة والثبات، الخشوع في الصلاة، بر الوالدين، الأمر بالمعروف والنهي عن المنكر، غض البصر وحفظ النفس).
- Store assets: `store/icon-512.png`, `store/feature-1024x500.png`.
- Screenshots of every current screen, phone and wide: `tool/design_capture/capture.bat` writes them to `IdeaProjects/design-capture/`; a PDF of the current design was shared with the designer.
- No real users, usage data, testimonials or press yet; do not invent any.

## Product Principles

1. Reviewed before published: trust comes from what is left out as much as what is shown.
2. The right clip for the moment: find what you need in a few taps, starting at the minute that matters.
3. Arabic and right-to-left first, not translated after.
4. Respect the user: no ads, no tracking, no account needed just to watch.
5. Easy to contribute, careful to accept: anyone signed in can suggest; admins decide.

## Accessibility & Inclusion

- Right-to-left layout throughout.
- The app's screens are tested to fit without overflow at text sizes ×1.0, ×1.3 and ×2.0 on a 320×568 phone, a 360×640 phone and a 1024×600 landscape screen.
