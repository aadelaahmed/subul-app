import 'package:google_sign_in_web/web_only.dart' as web;
import 'package:material_ui/material_ui.dart';

/// Google's sign-in button, drawn by Google Identity Services. A click signs in; the ID token arrives on
/// `GoogleSignIn.instance.authenticationEvents` (Google does not let a web page open its picker from its own button).
Widget googleWebButton() => web.renderButton(
      configuration: web.GSIButtonConfiguration(
        type: web.GSIButtonType.standard,
        theme: web.GSIButtonTheme.outline,
        size: web.GSIButtonSize.large,
        text: web.GSIButtonText.continueWith,
        shape: web.GSIButtonShape.pill,
        locale: 'ar',
        minimumWidth: 280,
      ),
    );
