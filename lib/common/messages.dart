import '../core/api_exception.dart';
import '../models/models.dart';
import 'sites.dart';

/// The Arabic message to show for a failed call. Server details are English, so known cases get
/// their own words and only unknown ones fall back to the server's detail.
///
/// [conflict] is what a 409 means where the call was made (e.g. "this slug is taken"); without it a
/// known server conflict gets its own Arabic, and an unknown one the server's words.
String errorMessage(Object error, {String? conflict}) {
  if (error is! ApiException) return 'حدث خطأ غير متوقع. حاول مرة أخرى.';
  if (error.isNetwork) return 'تعذّر الاتصال بالخادم. تحقّق من الإنترنت ثم أعد المحاولة.';
  if (error.isUnauthorized) return 'انتهت جلستك. سجّل الدخول مرة أخرى.';
  if (error.isForbidden) return 'هذه الصفحة للمشرفين فقط.';
  if (error.isNotFound) return 'لم يعد هذا المحتوى متاحًا.';
  if (error.isRateLimited) {
    // Two limits answer 429: sign-in per network address (a minute's wait) and suggestions per day.
    if (error.message.startsWith('Too many sign-in attempts')) {
      return 'محاولات دخول كثيرة من هذه الشبكة. انتظر دقيقة ثم حاول مرة أخرى.';
    }
    return 'وصلت إلى عدد الاقتراحات المسموح اليوم. حاول غدًا.';
  }
  if (error.isUnavailable) return 'هذه الطريقة في الدخول غير متاحة الآن.';
  if (error.isConflict) return conflict ?? conflictMessage(error.message);
  if (error.statusCode == 400) {
    for (final field in error.fieldErrors.keys) {
      final text = fieldMessage(field);
      if (text != null) return text;
    }
    return 'تحقّق من البيانات: ${error.message}';
  }
  return 'حدث خطأ في الخادم (${error.statusCode}). حاول بعد قليل.';
}

/// Arabic text for a field the server rejected, or null when the field is unknown here.
///
/// The server sends these field names in `errors` for bean validation and for its own rules
/// (see `ApiException.badRequest(field, message)` in the backend).
String? fieldMessage(String field) => switch (field) {
      // The sites come from the server (GET /api/v1/link-sites), so a site added there is named here too.
      'url' => 'رابط الفيديو غير مقبول. الصق الرابط كاملًا${_from(sitesText(LinkKind.video))}.',
      'audioUrl' => 'الرابط السمعي غير مقبول. الصق الرابط كاملًا${_from(sitesText(LinkKind.audio))}.',
      'babId' => 'اختر الباب.',
      'babIds' => 'اختر بابًا واحدًا على الأقل.',
      'reason' => 'السبب طويل جدًا: 1000 حرف كحد أقصى.',
      'startSec' => 'وقت البداية غير صالح، أو بعد نهاية الفيديو.',
      'endSec' => 'وقت النهاية يجب أن يكون بعد البداية وداخل مدة الفيديو.',
      'title' => 'اكتب عنوانًا للمقطع.',
      'summary' => 'الملخص أطول من المسموح.',
      'sourceId' => 'المصدر غير موجود. اختر مصدرًا آخر.',
      'existingClipId' => 'هذا المقطع من فيديو مختلف عن الاقتراح.',
      'clipIds' => 'تغيّرت مقاطع الباب. أعد التحميل ثم رتّب مرة أخرى.',
      'length' => 'لم نعرف مدة هذا المقطع: أضف وقت النهاية، أو اختر قصير أو متوسط أو طويل.',
      'picture' => 'تعذّرت قراءة الصورة. اختر صورة JPEG أو PNG أصغر من 10 ميغابايت.',
      _ => null,
    };

String _from(String? sites) => sites == null ? '' : ' من $sites';

/// The message for a server field error that a form cannot show next to a field, or null when the
/// form shows them all. A form passes the fields it marks itself; anything else (a field it has no
/// input for, or one without Arabic words) must still reach the user, e.g. in a snackbar.
String? unshownFieldError(ApiException error, Set<String> formFields) {
  for (final entry in error.fieldErrors.entries) {
    if (formFields.contains(entry.key) && fieldMessage(entry.key) != null) continue;
    return fieldMessage(entry.key) ?? 'تحقّق من البيانات: ${entry.value}';
  }
  return null;
}

/// Arabic for the conflicts the server reports (409), by the start of its English detail.
String conflictMessage(String serverDetail) {
  if (serverDetail.startsWith('This change conflicts with existing data')) {
    return 'يتعارض هذا مع بيانات موجودة: قيمة مستخدمة من قبل، أو عنصر ما زال مرتبطًا بغيره.';
  }
  if (serverDetail.startsWith('This suggestion is already')) return 'رُوجع هذا الاقتراح بالفعل. حدّث القائمة.';
  if (serverDetail.startsWith('This suggestion expired')) return 'انتهت مهلة هذا الاقتراح قبل مراجعته.';
  if (serverDetail.contains('are only in this bab')) {
    return 'في هذا الباب مقاطع لا توجد في أي باب آخر. أضفها إلى باب آخر أو احذفها أولًا، أو أخفِ الباب بدل حذفه.';
  }
  return serverDetail;
}
