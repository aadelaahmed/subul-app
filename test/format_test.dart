import 'package:flutter_test/flutter_test.dart';
import 'package:subul/common/format.dart';
import 'package:subul/common/messages.dart';
import 'package:subul/core/api_exception.dart';

void main() {
  test('clock', () {
    expect(clock(0), '0:00');
    expect(clock(125), '2:05');
    expect(clock(2465), '41:05');
    expect(clock(3723), '1:02:03');
  });

  test('parseClock reads seconds, m:ss and h:mm:ss, also in Arabic-Indic digits', () {
    expect(parseClock('90'), 90);
    expect(parseClock('1:30'), 90);
    expect(parseClock(' 41:05 '), 2465);
    expect(parseClock('1:02:03'), 3723);
    expect(parseClock('٤١:٠٥'), 2465);
    for (final bad in ['', '1:75', 'abc', '1::2', '1:2:3:4', '-5']) {
      expect(parseClock(bad), isNull, reason: bad);
    }
  });

  test('Arabic counting words', () {
    expect(clipsLabel(0), 'لا مقاطع بعد');
    expect(clipsLabel(1), 'مقطع واحد');
    expect(clipsLabel(2), 'مقطعان');
    expect(clipsLabel(7), '7 مقاطع');
    expect(clipsLabel(12), '12 مقطعًا');
    expect(minutesLabel(50), 'دقيقة');
    expect(minutesLabel(420), '7 دقائق');
    final now = DateTime(2026, 12, 2, 12);
    expect(daysLeftLabel(now.add(const Duration(hours: 5)), now: now), 'اليوم');
    expect(daysLeftLabel(now.add(const Duration(days: 2, hours: 1)), now: now), 'بعد يومين');
    expect(daysLeftLabel(now.add(const Duration(days: 6, hours: 1)), now: now), 'بعد 6 أيام');
  });

  test('error messages are Arabic and specific', () {
    expect(errorMessage(const ApiException.network('x')), contains('تعذّر الاتصال'));
    expect(errorMessage(const ApiException(statusCode: 429, message: 'Too many')), contains('حاول غدًا'));
    // The sign-in limit (P2-5) is a short wait, not "tomorrow".
    expect(
        errorMessage(const ApiException(
            statusCode: 429, message: 'Too many sign-in attempts from this address. Try again in 3 seconds.')),
        allOf(contains('محاولات دخول كثيرة'), isNot(contains('غدًا'))));
    expect(errorMessage(const ApiException(statusCode: 400, message: 'bad', fieldErrors: {'reason': 'short'})),
        fieldMessage('reason'));
    // Known conflicts are translated (P2-11); unknown ones keep the server's words.
    expect(errorMessage(const ApiException(statusCode: 409, message: 'This suggestion is already accepted')),
        'رُوجع هذا الاقتراح بالفعل. حدّث القائمة.');
    expect(errorMessage(const ApiException(statusCode: 409, message: 'Something new')), 'Something new');
    expect(errorMessage(StateError('boom')), contains('غير متوقع'));
  });

  test('a 400 shows the first field it has Arabic words for', () {
    const e = ApiException(statusCode: 400, message: 'x', fieldErrors: {'mystery': 'm', 'babIds': 'none'});
    expect(errorMessage(e), fieldMessage('babIds'));
    expect(errorMessage(const ApiException(statusCode: 400, message: 'Invalid thing', fieldErrors: {'mystery': 'm'})),
        'تحقّق من البيانات: Invalid thing');
  });

  test('field errors a form cannot show are still reported', () {
    const shown = ApiException(statusCode: 400, message: 'x', fieldErrors: {'url': 'bad'});
    expect(unshownFieldError(shown, {'url', 'title'}), isNull);
    const noInput = ApiException(statusCode: 400, message: 'x', fieldErrors: {'url': 'bad', 'babIds': 'none'});
    expect(unshownFieldError(noInput, {'url', 'title'}), fieldMessage('babIds'));
    const unknown = ApiException(statusCode: 400, message: 'x', fieldErrors: {'mystery': 'Something odd'});
    expect(unshownFieldError(unknown, {'mystery'}), 'تحقّق من البيانات: Something odd');
  });

  test('start time written in a link, read like the server does', () {
    expect(startFromLink('https://youtu.be/dQw4w9WgXcQ?t=75'), 75);
    expect(startFromLink('https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=2m5s'), 125);
    expect(startFromLink('https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=1h2m3s'), 3723);
    expect(startFromLink('https://www.youtube.com/embed/dQw4w9WgXcQ?start=90'), 90);
    expect(startFromLink('https://youtu.be/dQw4w9WgXcQ#t=40'), 40);
    expect(startFromLink('https://youtu.be/dQw4w9WgXcQ'), isNull);
    expect(startFromLink('https://youtu.be/dQw4w9WgXcQ?t=abc'), isNull);
    expect(startFromLink('https://youtu.be/x?t=0'), isNull);
    expect(startFromLink('hello'), isNull);
    // As people type times, like the server since Task 3 (audit P2-8).
    expect(startFromLink('https://youtu.be/dQw4w9WgXcQ?t=1:30'), 90);
    expect(startFromLink('https://youtu.be/dQw4w9WgXcQ?t=1%3A02%3A03'), 3723);
    expect(startFromLink('https://youtu.be/dQw4w9WgXcQ?t=0:00'), isNull);
  });

  test('known server conflicts read in Arabic; a call site can say what its conflict means', () {
    expect(conflictMessage('This change conflicts with existing data (duplicate value, or the row is still in use).'),
        contains('يتعارض'));
    expect(conflictMessage('This suggestion is already accepted'), 'رُوجع هذا الاقتراح بالفعل. حدّث القائمة.');
    expect(conflictMessage('This suggestion expired before it was reviewed'), contains('انتهت مهلة'));
    expect(conflictMessage('3 clip(s) are only in this bab and would disappear from the app.'), contains('أخفِ الباب'));
    expect(conflictMessage('Something new'), 'Something new');
    const e = ApiException(statusCode: 409, message: 'This change conflicts with existing data');
    expect(errorMessage(e, conflict: 'هذا المعرّف مستخدم'), 'هذا المعرّف مستخدم');
    expect(errorMessage(const ApiException(statusCode: 500, message: 'x'), conflict: 'ignored'), contains('(500)'));
  });

  test('every status code a screen can meet has Arabic words', () {
    String msg(int status, {Map<String, String> errors = const {}}) =>
        errorMessage(ApiException(statusCode: status, message: 'Server words', fieldErrors: errors));
    expect(msg(401), contains('سجّل الدخول'));
    expect(msg(403), contains('للمشرفين'));
    expect(msg(404), contains('لم يعد'));
    expect(msg(409), 'Server words'); // conflicts explain themselves (e.g. already reviewed)
    expect(msg(429), contains('حاول غدًا'));
    expect(msg(503), contains('غير متاحة'));
    expect(msg(500), contains('(500)'));
    expect(msg(400), 'تحقّق من البيانات: Server words');
    for (final field in ['url', 'babId', 'babIds', 'reason', 'startSec', 'endSec', 'title', 'summary', 'sourceId',
        'existingClipId', 'clipIds', 'length']) {
      expect(fieldMessage(field), isNotNull, reason: field);
      expect(msg(400, errors: {field: 'x'}), fieldMessage(field), reason: field);
    }
  });
}
