import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../data/repositories.dart';
import '../domain/hebrew_date.dart';
import '../domain/models.dart';

/// מזהי לקוח OAuth (אינם סודיים; אין client secret באפליקציה - סעיף 15.4).
class GoogleConfig {
  /// iOS client ID מ-Google Cloud (סוג iOS, bundle com.eliorsasi.calio).
  static const iosClientId = String.fromEnvironment(
    'GOOGLE_IOS_CLIENT_ID',
    defaultValue: _committedIosClientId,
  );
  static const _committedIosClientId =
      '871039096659-vg5cq2lfd9g170rd212m40bljvjcuqgh.apps.googleusercontent.com';

  static bool get configured =>
      iosClientId.isNotEmpty && defaultTargetPlatform == TargetPlatform.iOS;

  static String get _reversed => iosClientId.split('.').reversed.join('.');
  static String get redirectUrl => '$_reversed:/oauthredirect';

  static const scopes = [
    'openid',
    'email',
    'https://www.googleapis.com/auth/calendar',
    // ייבוא משימות מ-Google Tasks
    'https://www.googleapis.com/auth/tasks',
  ];
  static const discovery =
      'https://accounts.google.com/.well-known/openid-configuration';
}

/// אחסון טוקנים: Keychain/Keystore. ניתן להחלפה בבדיקות.
abstract class TokenStore {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

class SecureTokenStore implements TokenStore {
  final _s = const FlutterSecureStorage();
  @override
  Future<String?> read(String key) => _s.read(key: key);
  @override
  Future<void> write(String key, String? value) =>
      value == null ? _s.delete(key: key) : _s.write(key: key, value: value);
}

/// Google Calendar ישירות דרך ה-API (סעיפים 5, 5.1, 15.4).
/// מטמון בחלון זמן כמו ביומני המכשיר; כתיבה ישירה ל-Google; טוקנים מאובטחים.
class GoogleCalendarService extends ChangeNotifier {
  static const provider = 'google';
  static const _api = 'https://www.googleapis.com/calendar/v3';
  final Map<String, List<int>> _defaults = {};

  final CalioRepository repo;
  final CivilDate Function() today;
  final TokenStore tokens;
  final http.Client client;
  final FlutterAppAuth? _appAuth;

  GoogleCalendarService(
    this.repo, {
    required this.today,
    TokenStore? tokens,
    http.Client? client,
    FlutterAppAuth? appAuth,
  })  : tokens = tokens ?? SecureTokenStore(),
        client = client ?? http.Client(),
        _appAuth = appAuth;

  bool get connected => repo.setting('google.connected') == '1';

  /// ההרשאה פגה/בוטלה ב-Google - צריך להתחבר מחדש (האירועים נשמרים).
  bool get needsReauth => repo.setting('google.reauth') == '1';

  /// אחרי סנכרון מוצלח (יומני האייפון מסירים את העותקים של יומני Google)
  void Function()? onSynced;
  String? get account => repo.setting('google.account');
  DateTime? get lastSync {
    final v = repo.setting('google.lastSync');
    return v == null ? null : DateTime.fromMillisecondsSinceEpoch(int.parse(v));
  }

  String? lastError;
  bool syncing = false;

  String? _accessToken;
  DateTime? _accessExpiry;

  /// התחברות דרך דפדפן המערכת (ללא סיסמה בתוך Calio).
  Future<bool> connect() async {
    if (!GoogleConfig.configured) {
      lastError = 'חיבור Google עדיין לא הוגדר בגרסה הזו';
      notifyListeners();
      return false;
    }
    try {
      final r =
          await (_appAuth ?? const FlutterAppAuth()).authorizeAndExchangeCode(
        AuthorizationTokenRequest(
          GoogleConfig.iosClientId,
          GoogleConfig.redirectUrl,
          discoveryUrl: GoogleConfig.discovery,
          scopes: GoogleConfig.scopes,
          promptValues: const ['consent'],
        ),
      );
      await _store(
        r.accessToken,
        r.accessTokenExpirationDateTime,
        r.refreshToken,
      );
      final email = _emailFromIdToken(r.idToken);
      if (email != null) repo.setSetting('google.account', email);
      repo.setSetting('google.connected', '1');
      repo.setSetting('google.reauth', '');
      lastError = null;
      await sync();
      return true;
    } on FlutterAppAuthUserCancelledException {
      return false;
    } catch (e) {
      lastError = 'ההתחברות נכשלה: ${friendlyError(e)}';
      notifyListeners();
      return false;
    }
  }

  /// ניתוק: מחיקת טוקנים ועותק מקומי. ב-Google לא נמחק דבר.
  Future<void> disconnect() async {
    final refresh = await tokens.read('google.refresh');
    if (refresh != null) {
      try {
        await client.post(
          Uri.parse('https://oauth2.googleapis.com/revoke'),
          body: {'token': refresh},
        );
      } catch (_) {
        /* ניתוק מקומי ממשיך גם בלי רשת */
      }
    }
    await tokens.write('google.refresh', null);
    _accessToken = null;
    repo.setSetting('google.connected', '0');
    repo.setSetting('google.dedupDone', '0');
    repo.removeProviderData(provider);
    notifyListeners();
  }

  Future<void> _store(String? access, DateTime? expiry, String? refresh) async {
    _accessToken = access;
    _accessExpiry = expiry;
    if (refresh != null) await tokens.write('google.refresh', refresh);
  }

  static String? _emailFromIdToken(String? idToken) {
    if (idToken == null) return null;
    final parts = idToken.split('.');
    if (parts.length < 2) return null;
    try {
      final payload = utf8.decode(
        base64Url.decode(base64Url.normalize(parts[1])),
      );
      return (jsonDecode(payload) as Map<String, dynamic>)['email'] as String?;
    } catch (_) {
      return null;
    }
  }

  Future<String> _token() async {
    if (_accessToken != null &&
        _accessExpiry != null &&
        _accessExpiry!.isAfter(
          DateTime.now().add(const Duration(minutes: 1)),
        )) {
      return _accessToken!;
    }
    final refresh = await tokens.read('google.refresh');
    if (refresh == null) throw const GoogleAuthExpired();
    final TokenResponse r;
    try {
      r = await (_appAuth ?? const FlutterAppAuth()).token(
        TokenRequest(
          GoogleConfig.iosClientId,
          GoogleConfig.redirectUrl,
          discoveryUrl: GoogleConfig.discovery,
          refreshToken: refresh,
          // בלי scopes: רענון מבקש רק את ההרשאות שכבר אושרו (אחרת invalid_scope)
        ),
      );
    } catch (e) {
      // ההרשאה פגה או בוטלה ב-Google: לא לנסות שוב ושוב - לבקש התחברות מחדש
      if ('$e'.contains('invalid_grant')) {
        await tokens.write('google.refresh', null);
        _accessToken = null;
        repo.setSetting('google.reauth', '1');
        lastError = 'צריך להתחבר מחדש ל-Google';
        notifyListeners();
        throw const GoogleAuthExpired();
      }
      rethrow;
    }
    await _store(
      r.accessToken,
      r.accessTokenExpirationDateTime,
      r.refreshToken,
    );
    return r.accessToken!;
  }

  /// קריאת API עם ניסיון חוזר מתון (backoff) על 429/5xx.
  /// קריאה ל-API אחר של Google באותה התחברות (למשל Google Tasks).
  Future<Map<String, dynamic>> callApi(
    String method,
    String url, {
    Map<String, String>? query,
    Object? body,
  }) =>
      _call(method, '', query: query, body: body, base: url);

  Future<Map<String, dynamic>> _call(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    String? base,
  }) async {
    var delay = const Duration(milliseconds: 500);
    for (var attempt = 0;; attempt++) {
      final token = await _token();
      final uri =
          Uri.parse('${base ?? _api}$path').replace(queryParameters: query);
      final headers = {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      };
      final http.Response res = switch (method) {
        'GET' => await client.get(uri, headers: headers),
        'POST' => await client.post(
            uri,
            headers: headers,
            body: jsonEncode(body),
          ),
        'PATCH' => await client.patch(
            uri,
            headers: headers,
            body: jsonEncode(body),
          ),
        'DELETE' => await client.delete(uri, headers: headers),
        _ => throw ArgumentError(method),
      };
      if (res.statusCode == 401) {
        _accessToken = null;
        if (attempt == 0) continue;
        throw const GoogleAuthExpired();
      }
      if ((res.statusCode == 429 || res.statusCode >= 500) && attempt < 4) {
        await Future<void>.delayed(delay);
        delay *= 2;
        continue;
      }
      if (res.statusCode >= 400)
        throw GoogleApiException(res.statusCode, res.body);
      if (res.body.isEmpty) return const {};
      return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    }
  }

  (CivilDate, CivilDate) get window =>
      (today().addDays(-62), today().addDays(400));

  Future<void> sync() async {
    if (!connected || syncing) return;
    syncing = true;
    notifyListeners();
    try {
      final existing = {for (final c in repo.calendars()) c.id: c};
      final list = await _call('GET', '/users/me/calendarList');
      final calendars = <CalendarInfo>[];
      var order = 200;
      for (final m in (list['items'] as List? ?? const [])
          .cast<Map<String, dynamic>>()) {
        if (m['deleted'] == true) continue;
        final id = '$provider:${m['id']}';
        final prev = existing[id];
        _defaults[id] = [
          for (final r in (m['defaultReminders'] as List? ?? const [])
              .cast<Map<String, dynamic>>())
            (r['minutes'] as num?)?.toInt() ?? 10,
        ];
        final role = m['accessRole'] as String? ?? 'reader';
        if (m['primary'] == true) repo.setSetting('calprimary:$id', '1');
        // השם במקור (לזיהוי אותו יומן שמגיע גם דרך האייפון)
        repo.setSetting(
          'calsrcname:$id',
          [
            if (m['summary'] case final String a) a,
            if (m['summaryOverride'] case final String b) b,
          ].join('\n'),
        );
        repo.setSetting('calrole:$id', role);
        final look = repo.syncedLook(
          id,
          prev,
          (m['summaryOverride'] ?? m['summary'] ?? '') as String,
          snapToPalette(_hexColor(m['backgroundColor'] as String?)),
        );
        calendars.add(
          CalendarInfo(
            id: id,
            provider: provider,
            accountId: account,
            displayName: look.$1,
            color: look.$2,
            visible: prev?.visible ?? (m['selected'] as bool? ?? true),
            writable: role == 'owner' || role == 'writer',
            sortOrder: prev?.sortOrder ?? order++,
          ),
        );
      }
      final (from, to) = window;
      final events = <CalEvent>[];
      // אירועים שמישהו אחר הוסיף ליומן משותף מאז הסנכרון הקודם
      final prevSync = int.tryParse(repo.setting('google.lastSync') ?? '');
      final me = account?.toLowerCase();
      final fresh = <String, Map<String, String>>{};
      for (final c in calendars) {
        final gid = c.id.substring(provider.length + 1);
        String? page;
        do {
          final r = await _call(
            'GET',
            '/calendars/${Uri.encodeComponent(gid)}/events',
            query: {
              'singleEvents': 'true',
              'timeMin': from.toLocalDateTime().toUtc().toIso8601String(),
              'timeMax': to.toLocalDateTime().toUtc().toIso8601String(),
              'maxResults': '2500',
              'showDeleted': 'false',
              if (page != null) 'pageToken': page,
            },
          );
          for (final e in (r['items'] as List? ?? const [])
              .cast<Map<String, dynamic>>()) {
            final ev = eventFromGoogle(e, c.id, defaults: _defaults[c.id]);
            if (ev != null) events.add(ev);
            final by = addedByOther(e, me, prevSync, writable: c.writable);
            if (ev != null && by != null) {
              fresh.putIfAbsent(
                (e['recurringEventId'] ?? e['id']) as String,
                () => {'id': ev.id, 'by': by},
              );
            }
          }
          page = r['nextPageToken'] as String?;
        } while (page != null);
      }
      repo.replaceProviderWindow(provider, calendars, events, from, to);
      if (fresh.isNotEmpty) {
        final all = [...fromOthers];
        for (final f in fresh.values) {
          if (!all.any((x) => x['id'] == f['id'])) all.add(f);
        }
        repo.setSetting(
          'google.fromOthers',
          jsonEncode(all.length > 30 ? all.sublist(all.length - 30) : all),
        );
      }
      repo.setSetting(
        'google.lastSync',
        DateTime.now().millisecondsSinceEpoch.toString(),
      );
      onSynced?.call();
      _hideDuplicateDeviceCalendars();
      lastError = null;
    } on GoogleAuthExpired {
      lastError = 'ההרשאה פגה - צריך להתחבר מחדש';
    } catch (e) {
      lastError = friendlyError(e);
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  /// אירוע שאדם אחר יצר ביומן שאפשר לכתוב בו (יומן משותף), אחרי הסנכרון
  /// הקודם. לא הזמנות (שם גוגל כבר שולחת הודעה), לא בסנכרון הראשון.
  /// מחזיר את שם היוצר, או null.
  static String? addedByOther(
    Map<String, dynamic> e,
    String? me,
    int? since, {
    required bool writable,
  }) {
    if (since == null || me == null || !writable) return null;
    final creator = e['creator'] as Map<String, dynamic>?;
    final email = (creator?['email'] as String?)?.toLowerCase();
    if (email == null || email == me) return null;
    final created = DateTime.tryParse(e['created'] as String? ?? '');
    if (created == null || created.millisecondsSinceEpoch <= since) return null;
    final invited = (e['attendees'] as List? ?? const []).any(
      (a) => a is Map && a['self'] == true,
    );
    if (invited) return null;
    final name = (creator?['displayName'] as String?)?.trim();
    return name == null || name.isEmpty ? email.split('@').first : name;
  }

  /// הרשימה שממתינה להצגה: [{id, by}].
  List<Map<String, String>> get fromOthers {
    try {
      final l = jsonDecode(repo.setting('google.fromOthers') ?? '[]') as List;
      return [
        for (final m in l.cast<Map<String, dynamic>>())
          {'id': m['id'] as String, 'by': m['by'] as String? ?? ''},
      ];
    } catch (_) {
      return const [];
    }
  }

  void clearFromOthers() {
    repo.setSetting('google.fromOthers', '[]');
    notifyListeners();
  }

  /// מניעת כפילות (סעיף 5.4): אותו חשבון Google גם דרך יומן המכשיר וגם ישירות.
  /// בפעם הראשונה בלבד מסתירים את יומני המכשיר של אותו חשבון. הנתונים נשארים,
  /// והמשתמש יכול להציג אותם שוב בתפריט.
  void _hideDuplicateDeviceCalendars() {
    if (repo.setting('google.dedupDone') == '1') return;
    final acc = account?.toLowerCase();
    for (final c in repo.calendars().where((c) => c.provider == 'device')) {
      final src = (c.accountId ?? '').toLowerCase();
      if ((acc != null && src == acc) ||
          src.contains('gmail') ||
          src == 'google') {
        repo.saveCalendar(c.copyWith(visible: false));
      }
    }
    repo.setSetting('google.dedupDone', '1');
  }

  static int _hexColor(String? hex) {
    if (hex == null || hex.length != 7) return 0xFF419CF5;
    return 0xFF000000 | int.parse(hex.substring(1), radix: 16);
  }

  @visibleForTesting
  static CalEvent? eventFromGoogle(
    Map<String, dynamic> e,
    String calendarId, {
    List<int>? defaults,
  }) {
    // התראות האירוע: מותאמות, או ברירת המחדל של היומן
    final rem = e['reminders'] as Map<String, dynamic>?;
    final reminders = rem == null || rem['useDefault'] == true
        ? (defaults ?? const <int>[])
        : [
            for (final o in (rem['overrides'] as List? ?? const [])
                .cast<Map<String, dynamic>>())
              // יום שלם: אצל Google לפני חצות, ב-Calio לפני 9:00 של היום
              ((o['minutes'] as num?)?.toInt() ?? 10) +
                  ((e['start'] as Map?)?['date'] != null ? 540 : 0),
          ];
    if (e['status'] == 'cancelled') return null;
    final id = e['id'] as String?;
    final start = e['start'] as Map<String, dynamic>?;
    final end = e['end'] as Map<String, dynamic>?;
    if (id == null || start == null || end == null) return null;
    final title = (e['summary'] as String?)?.trim();
    final attendees = [
      for (final a
          in (e['attendees'] as List? ?? const []).cast<Map<String, dynamic>>())
        if (a['email'] != null && a['resource'] != true)
          Attendee(
            a['email'] as String,
            name: a['displayName'] as String?,
            status: a['responseStatus'] as String? ?? 'needsAction',
            self: a['self'] == true,
            organizer: a['organizer'] == true,
          ),
    ];
    final common = (
      id: '$provider:${calendarId.substring(provider.length + 1)}:$id',
      title: title == null || title.isEmpty ? '(ללא כותרת)' : title,
    );
    if (start['date'] != null) {
      final s = CivilDate.parse(start['date'] as String);
      var en = CivilDate.parse((end['date'] ?? start['date']) as String);
      if (!en.isAfter(s)) en = s.addDays(1);
      return CalEvent(
        id: common.id,
        calendarId: calendarId,
        title: common.title,
        description: e['description'] as String?,
        location: e['location'] as String?,
        allDay: true,
        startDate: s,
        endDateExclusive: en,
        timezone: (start['timeZone'] as String?) ?? 'Asia/Jerusalem',
        providerEventId: id,
        etag: e['etag'] as String?,
        updatedAt: DateTime.now().toUtc(),
        meetingUrl: e['hangoutLink'] as String?,
        reminders: reminders,
        attendees: attendees,
      );
    }
    final s = DateTime.tryParse(start['dateTime'] as String? ?? '');
    final en = DateTime.tryParse(end['dateTime'] as String? ?? '');
    if (s == null || en == null) return null;
    return CalEvent(
      id: common.id,
      calendarId: calendarId,
      title: common.title,
      description: e['description'] as String?,
      location: e['location'] as String?,
      allDay: false,
      startUtc: s.toUtc(),
      endUtc: (en.isBefore(s) ? s : en).toUtc(),
      timezone: (start['timeZone'] as String?) ?? 'Asia/Jerusalem',
      providerEventId: id,
      etag: e['etag'] as String?,
      updatedAt: DateTime.now().toUtc(),
      meetingUrl: e['hangoutLink'] as String?,
      reminders: reminders,
      attendees: attendees,
    );
  }

  Map<String, dynamic> _toGoogle(CalEvent e) => {
        'summary': e.title,
        'description': e.description,
        'location': e.location,
        'start': e.allDay
            ? {'date': e.startDate!.iso}
            : {
                'dateTime': e.startUtc!.toIso8601String(),
                'timeZone': e.timezone
              },
        'end': e.allDay
            ? {'date': e.endDateExclusive!.iso}
            : {'dateTime': e.endUtc!.toIso8601String(), 'timeZone': e.timezone},
        if (e.attendees.isNotEmpty)
          'attendees': [
            for (final a in e.attendees)
              {
                'email': a.email,
                if (a.name != null) 'displayName': a.name,
                'responseStatus': a.status,
              },
          ],
        // בקשה ליצירת קישור Google Meet חדש
        if (e.meetingUrl == createMeetMarker)
          'conferenceData': {
            'createRequest': {
              'requestId': newId(),
              'conferenceSolutionKey': {'type': 'hangoutsMeet'},
            },
          },
      };

  Future<void> saveToGoogle(CalEvent e) async {
    final gid = Uri.encodeComponent(
      e.calendarId.substring(provider.length + 1),
    );
    if (e.providerEventId == null) {
      await _call(
        'POST',
        '/calendars/$gid/events',
        query: const {'conferenceDataVersion': '1', 'sendUpdates': 'all'},
        body: _toGoogle(e),
      );
    } else {
      await _call(
        'PATCH',
        '/calendars/$gid/events/${Uri.encodeComponent(e.providerEventId!)}',
        query: const {'conferenceDataVersion': '1', 'sendUpdates': 'all'},
        body: _toGoogle(e),
      );
    }
    await sync();
  }

  /// תשובה להזמנה (מגיע / לא מגיע / אולי). המארגן מקבל עדכון במייל.
  /// [comment]: הערה למארגן (למשל הצעת זמן אחר) - מגיעה אליו במייל העדכון.
  Future<void> respond(CalEvent e, String status, {String? comment}) async {
    final gid = Uri.encodeComponent(
      e.calendarId.substring(provider.length + 1),
    );
    await _call(
      'PATCH',
      '/calendars/$gid/events/${Uri.encodeComponent(e.providerEventId!)}',
      query: const {'sendUpdates': 'all'},
      body: {
        'attendees': [
          for (final a in e.attendees)
            {
              'email': a.email,
              if (a.name != null) 'displayName': a.name,
              'responseStatus': a.self ? status : a.status,
              if (a.self && comment != null) 'comment': comment,
            },
        ],
      },
    );
    await sync();
  }

  Future<void> deleteFromGoogle(CalEvent e) async {
    final gid = Uri.encodeComponent(
      e.calendarId.substring(provider.length + 1),
    );
    await _call(
      'DELETE',
      '/calendars/$gid/events/${Uri.encodeComponent(e.providerEventId!)}',
    );
    await sync();
  }

  // ---------- ניהול יומנים ב-Google ----------
  String _gid(String calId) => calId.substring(provider.length + 1);
  static String _hex(int argb) =>
      '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  /// שם (summaryOverride - רק אצלך) וצבע של יומן ב-Google.
  Future<void> updateCalendarLook(
    String calId, {
    required String name,
    required int color,
  }) async {
    await _call(
      'PATCH',
      '/users/me/calendarList/${Uri.encodeComponent(_gid(calId))}',
      query: {'colorRgbFormat': 'true'},
      body: {
        'summaryOverride': name,
        'backgroundColor': _hex(color),
        'foregroundColor': '#000000',
      },
    );
  }

  /// יומן חדש בחשבון Google; מחזיר את המזהה בקליאו.
  Future<String> createCalendar(String name, int color) async {
    final r = await _call('POST', '/calendars', body: {'summary': name});
    final gid = r['id'] as String;
    final id = '$provider:$gid';
    await updateCalendarLook(id, name: name, color: color);
    return id;
  }

  /// מחיקה: יומן שלך (לא הראשי) נמחק; יומן של מישהו אחר - רק מוסר מהרשימה.
  Future<void> deleteCalendar(String calId) async {
    final owner = repo.setting('calrole:$calId') == 'owner';
    await _call(
      'DELETE',
      owner
          ? '/calendars/${Uri.encodeComponent(_gid(calId))}'
          : '/users/me/calendarList/${Uri.encodeComponent(_gid(calId))}',
    );
  }
}

/// הודעת שגיאה קצרה וברורה במקום טקסט טכני ארוך.
String friendlyError(Object e) {
  final t = '$e';
  if (isGoogleAuthError(e)) return 'צריך להתחבר מחדש ל-Google';
  if (t.contains('SocketException') || t.contains('Failed host lookup')) {
    return 'אין חיבור לאינטרנט';
  }
  if (e is GoogleApiException) return 'Google החזיר שגיאה ${e.status}';
  if (t.contains('SqliteException')) return 'שגיאה בשמירה במכשיר';
  if (t.contains('PlatformException')) return 'שגיאה ביומן של המכשיר';
  return t.length > 120 ? '${t.substring(0, 120)}…' : t;
}

/// ההרשאה ל-Google פגה/בוטלה - נדרשת התחברות מחדש.
bool isGoogleAuthError(Object e) {
  final t = '$e';
  return e is GoogleAuthExpired ||
      t.contains('invalid_grant') ||
      t.contains('invalid_scope');
}

class GoogleAuthExpired implements Exception {
  const GoogleAuthExpired();
  @override
  String toString() => 'ההרשאה ל-Google פגה';
}

class GoogleApiException implements Exception {
  final int status;
  final String body;
  GoogleApiException(this.status, this.body);
  @override
  String toString() => 'Google API $status';
}
