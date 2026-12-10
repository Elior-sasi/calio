/// פרשת השבוע - מנהג ארץ ישראל. חישוב מקומי ודטרמיניסטי:
/// עוגנים: דברים בשבת חזון (לפני ט׳ באב), צו לפני פסח בשנה פשוטה, נצבים לפני ראש השנה.
/// סדר צירופי הפרשות נבחר כך שתוצאה זהה ל-Hebcal בכל השבתות בשנים ה׳תש״-ה׳תת״ק
/// (נבדק מול @hebcal/core; דגימה ב-test/unit/parasha_test.dart).
library;

import 'hebrew_date.dart';

const parshiyot = [
  'בראשית', 'נח', 'לך לך', 'וירא', 'חיי שרה', 'תולדות', 'ויצא', 'וישלח', 'וישב',
  'מקץ', //
  'ויגש', 'ויחי', 'שמות', 'וארא', 'בא', 'בשלח', 'יתרו', 'משפטים', 'תרומה',
  'תצוה', //
  'כי תשא', 'ויקהל', 'פקודי', 'ויקרא', 'צו', 'שמיני', 'תזריע', 'מצורע',
  'אחרי מות', 'קדושים', //
  'אמור', 'בהר', 'בחוקותי', 'במדבר', 'נשא', 'בהעלותך', 'שלח', 'קורח', 'חוקת',
  'בלק', //
  'פינחס', 'מטות', 'מסעי', 'דברים', 'ואתחנן', 'עקב', 'ראה', 'שופטים', 'כי תצא',
  'כי תבוא', //
  'נצבים', 'וילך', 'האזינו',
];

const _vayakhel = 21, _tzav = 24, _tazria = 26, _achrei = 28, _behar = 31;
const _chukat = 38,
    _matot = 41,
    _devarim = 43,
    _vaetchanan = 44,
    _nitzavim = 50;

const _orderLeap = [_matot, _vayakhel, _tazria, _achrei, _behar, _chukat];
const _orderRegular = [_vayakhel, _tazria, _achrei, _matot, _behar, _chukat];

class ParashaCalendar {
  final Map<int, Map<int, String>> _cycles = {};

  /// שם הפרשה לשבת נתונה (למשל "וישב" או "תזריע-מצורע"), או null אם אינה שבת
  /// או שבת של חג/חול המועד.
  String? parashaOn(CivilDate date) {
    if (date.weekday != 6) return null;
    final rd = date.fixed;
    final h = HebrewDate.fromFixed(rd);
    final startThisYear = HebrewDate(h.year, HebrewMonth.tishrei, 23).fixed;
    final cycleYear = rd >= startThisYear ? h.year : h.year - 1;
    return _cycles.putIfAbsent(cycleYear, () => _cycle(cycleYear))[rd];
  }

  static bool _holyOrMoed(int rd) {
    final h = HebrewDate.fromFixed(rd);
    final m = h.month, d = h.day;
    if (m == HebrewMonth.tishrei &&
        (d == 1 || d == 2 || d == 10 || (d >= 15 && d <= 22))) return true;
    if (m == HebrewMonth.nisan && d >= 15 && d <= 21) return true;
    if (m == HebrewMonth.sivan && d == 6) return true;
    return false;
  }

  static List<int> _shabbatot(int from, int to) {
    var r = from;
    while (r % 7 != 6) {
      r++;
    }
    final out = <int>[];
    for (; r < to; r += 7) {
      if (!_holyOrMoed(r)) out.add(r);
    }
    return out;
  }

  /// מחלק פרשות לשבתות עם צירופים לפי הרשימה. null אם אין התאמה.
  static List<String>? _assign(
    int first,
    int lastExclusive,
    int slots,
    Set<int> joins,
  ) {
    final out = <String>[];
    var i = first;
    while (i < lastExclusive) {
      if (joins.contains(i)) {
        out.add('${parshiyot[i]}-${parshiyot[i + 1]}');
        i += 2;
      } else {
        out.add(parshiyot[i]);
        i++;
      }
    }
    return out.length == slots ? out : null;
  }

  static Iterable<List<int>> _combinations(
    List<int> items,
    int k, [
    int start = 0,
  ]) sync* {
    if (k == 0) {
      yield const [];
      return;
    }
    for (var i = start; i <= items.length - k; i++) {
      for (final rest in _combinations(items, k - 1, i + 1)) {
        yield [items[i], ...rest];
      }
    }
  }

  static Map<int, String> _cycle(int y) {
    final start = HebrewDate(y, HebrewMonth.tishrei, 23).fixed;
    final end = HebrewDate(y + 1, HebrewMonth.tishrei, 23).fixed;
    final leap = HebrewDate.isLeapYear(y);
    final pesach = HebrewDate(y, HebrewMonth.nisan, 15).fixed;
    var tisha = HebrewDate(y, HebrewMonth.av, 9).fixed;
    if (tisha % 7 == 6) tisha++;
    final all = _shabbatot(start, end);
    final dev = all.lastWhere((s) => s < tisha);
    final prePesach = all.lastWhere((s) => s < pesach);
    final res = <int, String>{};

    final slotsA = all.where((s) => s < dev).toList();
    final k = _devarim - slotsA.length;
    final order = leap ? _orderLeap : _orderRegular;
    if (k >= 0 && k <= order.length) {
      for (final combo in _combinations(order, k)) {
        final a = _assign(0, _devarim, slotsA.length, combo.toSet());
        if (a == null) continue;
        final m = Map.fromIterables(slotsA, a);
        if (!leap && m[prePesach] != parshiyot[_tzav]) continue;
        res.addAll(m);
        break;
      }
    }
    res[dev] = parshiyot[_devarim];
    final slotsB = all.where((s) => s > dev).toList();
    final b =
        _assign(_vaetchanan, parshiyot.length, slotsB.length, {_nitzavim}) ??
            _assign(_vaetchanan, parshiyot.length, slotsB.length, const {});
    if (b != null) res.addAll(Map.fromIterables(slotsB, b));
    return res;
  }
}
