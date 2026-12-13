// Google's own sign-in button on the web (N25). The web plugin's code only compiles for browsers, so phones and the
// tests get a stub that has no button.
export 'google_web_button_stub.dart' if (dart.library.js_interop) 'google_web_button_web.dart';
