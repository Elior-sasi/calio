import 'package:flutter/material.dart';

import '../app/services.dart';
import '../integrations/google_calendar.dart';

/// הודעת שגיאה קצרה בעברית (לא טקסט טכני). כשההרשאה ל-Google פגה -
/// כפתור "התחברות מחדש" שפותח את מסך ההתחברות של Google ישירות.
void showErrorSnack(
  ScaffoldMessengerState messenger,
  AppServices services,
  String prefix,
  Object err,
) {
  final auth = isGoogleAuthError(err);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      duration: Duration(seconds: auth ? 10 : 5),
      content: Text('$prefix: ${friendlyError(err)}'),
      action: auth
          ? SnackBarAction(
              label: 'התחברות מחדש',
              onPressed: () => services.google.connect(),
            )
          : null,
    ),
  );
}
