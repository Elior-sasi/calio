/// אירועים פרטיים: הכותרת מוסתרת ("אירוע פרטי") עד פתיחה ב-Face ID / טביעת אצבע /
/// קוד הטלפון. הפתיחה תקפה עד שהאפליקציה יוצאת לרקע.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:local_auth/local_auth.dart';

import '../domain/models.dart';

class PrivacyLock extends ChangeNotifier with WidgetsBindingObserver {
  bool _unlocked = false;
  bool get unlocked => _unlocked;

  PrivacyLock() {
    try {
      WidgetsBinding.instance.addObserver(this);
    } catch (_) {} // בבדיקות יחידה אין binding
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && _unlocked) {
      _unlocked = false;
      notifyListeners();
    }
  }

  /// פתיחה (פעם אחת לכל שימוש באפליקציה). מחזיר אם הצליח.
  Future<bool> unlock() async {
    if (_unlocked) return true;
    try {
      final ok = await LocalAuthentication().authenticate(
        localizedReason: 'הצגת אירועים פרטיים',
      );
      if (ok) {
        _unlocked = true;
        notifyListeners();
      }
      return ok;
    } catch (_) {
      return false;
    }
  }

  void lock() {
    _unlocked = false;
    notifyListeners();
  }

  /// לבדיקות
  @visibleForTesting
  void forceUnlock() {
    _unlocked = true;
    notifyListeners();
  }
}

const privateTitle = 'אירוע פרטי';

final _originals = Expando<CalEvent>('privateOriginal');

/// עותק מוסתר של אירוע פרטי (לתצוגה כשהנעילה סגורה).
CalEvent maskPrivate(CalEvent e) {
  final m = e
      .copyMeta(
        tentative: e.tentative,
        categories: e.categories,
        isPrivate: true,
      )
      .maskTitle('🔒 $privateTitle');
  _originals[m] = e;
  return m;
}

/// האירוע המקורי של עותק מוסתר, או null אם האירוע לא מוסתר.
CalEvent? originalOfMasked(CalEvent e) => _originals[e];
