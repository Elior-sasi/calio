import ActivityKit
import AppIntents
import Contacts
import CoreLocation
import ContactsUI
import EventKit
import EventKitUI
import MapKit
import Flutter
import UIKit
import Vision
import WidgetKit
import UserNotifications
import flutter_local_notifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    // תזכורות לפי מקום: מנהל המיקום נוצר מוקדם כדי לקבל כניסה/יציאה גם כשהאפליקציה סגורה
    CalioLocation.shared.start()
    // נודניק כשהאפליקציה סגורה: הפעולה רצה ברקע ודורשת את התוספים
    FlutterLocalNotificationsPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "CalioDeviceCalendar") {
      CalioDeviceCalendar.register(with: registrar)
    }
    if let r2 = engineBridge.pluginRegistry.registrar(forPlugin: "CalioOpenFile") {
      CalioOpenFile.register(r2)
    }
    if let r3 = engineBridge.pluginRegistry.registrar(forPlugin: "CalioOcr") {
      CalioOcr.register(r3)
    }
    if let r4 = engineBridge.pluginRegistry.registrar(forPlugin: "CalioContacts") {
      CalioContacts.register(r4)
    }
    if let r6 = engineBridge.pluginRegistry.registrar(forPlugin: "CalioLocation") {
      CalioLocation.shared.register(r6)
    }
    if let r5 = engineBridge.pluginRegistry.registrar(forPlugin: "CalioLive") {
      CalioLiveActivity.register(r5)
    }
    if let r7 = engineBridge.pluginRegistry.registrar(forPlugin: "CalioWidgetData") {
      CalioWidgetData.register(r7)
    }
    if let r8 = engineBridge.pluginRegistry.registrar(forPlugin: "CalioAppIcon") {
      CalioAppIcon.register(r8)
    }
  }
}

/// בחירת סמל אפליקציה (הגדרות ← אייקון האפליקציה). ערוץ: calio/app_icon.
/// set(name): null = הסמל הראשי, או AppIconMiddle / AppIconNeutral.
enum CalioAppIcon {
  static func register(_ registrar: FlutterPluginRegistrar) {
    let ch = FlutterMethodChannel(name: "calio/app_icon", binaryMessenger: registrar.messenger())
    ch.setMethodCallHandler { call, result in
      switch call.method {
      case "current":
        result(UIApplication.shared.alternateIconName)
      case "set":
        let name = call.arguments as? String
        guard UIApplication.shared.supportsAlternateIcons else { result(false); return }
        UIApplication.shared.setAlternateIconName(name) { error in
          DispatchQueue.main.async {
            if let error = error {
              result(FlutterError(code: "icon", message: error.localizedDescription, details: nil))
            } else {
              result(true)
            }
          }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// נתונים לווידג׳טים דרך תיקייה משותפת (App Group): האירועים הקרובים של Calio
/// (כולל Google וחגים) ואירועי "ספירה לאחור". ערוץ: calio/widget.
enum CalioWidgetData {
  static let group = "group.com.eliorsasi.calio"
  static func register(_ registrar: FlutterPluginRegistrar) {
    let ch = FlutterMethodChannel(name: "calio/widget", binaryMessenger: registrar.messenger())
    ch.setMethodCallHandler { call, result in
      switch call.method {
      case "available":
        result(FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) != nil)
      case "write":
        // עותק מקומי ל-Siri ("מה יש לי היום") - עובד גם בלי App Group
        if let json = call.arguments as? String {
          UserDefaults.standard.set(json, forKey: "calio.snapshot")
        }
        guard let json = call.arguments as? String,
              let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else {
          result(false); return
        }
        do {
          try json.write(to: dir.appendingPathComponent("widget.json"), atomically: true, encoding: .utf8)
          if #available(iOS 14.0, *) { WidgetCenter.shared.reloadAllTimelines() }
          result(true)
        } catch {
          result(false)
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// גישה ליומני המכשיר דרך EventKit (iCloud, Google ושאר החשבונות שבהגדרות iOS) - סעיף 5.2.
/// ערוץ: calio/device_calendar. אירוע ושינוי ביומן נשלחים כ-"changed".
final class CalioDeviceCalendar: NSObject, EKEventViewDelegate {
  func eventViewController(_ controller: EKEventViewController, didCompleteWith action: EKEventViewAction) {
    controller.dismiss(animated: true)
    storeChanged()
  }

  static var shared: CalioDeviceCalendar?

  /// חוק חזרה של EventKit -> הפורמט של Calio ("FREQ=weekly;INTERVAL=1;BYDAY=0,2")
  static func calioRule(_ e: EKEvent) -> String? {
    guard let r = e.recurrenceRules?.first else { return nil }
    var p: [String] = []
    switch r.frequency {
    case .daily: p.append("FREQ=daily")
    case .weekly: p.append("FREQ=weekly")
    case .monthly: p.append("FREQ=monthly")
    case .yearly: p.append("FREQ=yearly")
    @unknown default: return nil
    }
    p.append("INTERVAL=\(max(1, r.interval))")
    if let end = r.recurrenceEnd {
      if let d = end.endDate {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        p.append("UNTIL=\(f.string(from: d))")
      } else if end.occurrenceCount > 0 {
        p.append("COUNT=\(end.occurrenceCount)")
      }
    }
    let days = r.daysOfTheWeek ?? []
    if r.frequency == .weekly, !days.isEmpty {
      p.append("BYDAY=" + days.map { String($0.dayOfTheWeek.rawValue - 1) }.sorted().joined(separator: ","))
    }
    if r.frequency == .monthly || r.frequency == .yearly {
      if let d = days.first, d.weekNumber != 0 {
        p.append(d.weekNumber < 0 ? "MODE=lastWeekday" : "MODE=nthWeekday")
      } else if r.daysOfTheMonth?.first?.intValue == -1 {
        p.append("MODE=lastDay")
      }
    }
    return p.joined(separator: ";")
  }

  /// הפורמט של Calio -> חוק EventKit. חזרה לפי התאריך העברי - לא נתמכת ביומני האייפון.
  static func ekRule(_ s: String, start: Date) -> EKRecurrenceRule? {
    var m: [String: String] = [:]
    for part in s.split(separator: ";") {
      let kv = part.split(separator: "=", maxSplits: 1).map(String.init)
      if kv.count == 2 { m[kv[0]] = kv[1] }
    }
    let freq: EKRecurrenceFrequency
    switch m["FREQ"] {
    case "daily": freq = .daily
    case "weekly": freq = .weekly
    case "monthly": freq = .monthly
    case "yearly": freq = .yearly
    default: return nil
    }
    let interval = Int(m["INTERVAL"] ?? "") ?? 1
    var end: EKRecurrenceEnd?
    if let u = m["UNTIL"] {
      let f = DateFormatter()
      f.locale = Locale(identifier: "en_US_POSIX")
      f.dateFormat = "yyyy-MM-dd"
      if let d = f.date(from: u) { end = EKRecurrenceEnd(end: d.addingTimeInterval(86399)) }
    } else if let c = Int(m["COUNT"] ?? ""), c > 0 {
      end = EKRecurrenceEnd(occurrenceCount: c)
    }
    let cal = Calendar(identifier: .gregorian)
    let wdNum = cal.component(.weekday, from: start) // 1 = ראשון
    var daysOfWeek: [EKRecurrenceDayOfWeek]?
    var daysOfMonth: [NSNumber]?
    if freq == .weekly, let b = m["BYDAY"], !b.isEmpty {
      daysOfWeek = b.split(separator: ",").compactMap { Int($0) }
        .compactMap { EKWeekday(rawValue: $0 + 1) }.map { EKRecurrenceDayOfWeek($0) }
    }
    if freq == .monthly, let wd = EKWeekday(rawValue: wdNum) {
      switch m["MODE"] {
      case "nthWeekday":
        let nth = (cal.component(.day, from: start) - 1) / 7 + 1
        daysOfWeek = [EKRecurrenceDayOfWeek(wd, weekNumber: nth)]
      case "lastWeekday": daysOfWeek = [EKRecurrenceDayOfWeek(wd, weekNumber: -1)]
      case "lastDay": daysOfMonth = [-1]
      default: break
      }
    }
    return EKRecurrenceRule(recurrenceWith: freq, interval: max(1, interval),
                            daysOfTheWeek: daysOfWeek, daysOfTheMonth: daysOfMonth,
                            monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil,
                            setPositions: nil, end: end)
  }

  /// סוג היומן לפי EventKit (לא לפי השם): מינוי, ימי הולדת, iCloud, Google, Exchange, באייפון
  static func kind(_ c: EKCalendar) -> String {
    switch c.type {
    case .subscription: return "subscription"
    case .birthday: return "birthday"
    case .exchange: return "exchange"
    case .local: return "local"
    default: break
    }
    let t = (c.source?.title ?? "").lowercased()
    if t == "icloud" { return "icloud" }
    if t.contains("gmail") || t.contains("google") { return "google" }
    return "caldav"
  }

  /// צבע ARGB (מ-Dart) ל-CGColor
  static func cgColor(_ argb: Int) -> CGColor {
    CGColor(srgbRed: CGFloat((argb >> 16) & 0xFF) / 255,
            green: CGFloat((argb >> 8) & 0xFF) / 255,
            blue: CGFloat(argb & 0xFF) / 255, alpha: 1)
  }
  private let store = EKEventStore()
  private let channel: FlutterMethodChannel

  init(channel: FlutterMethodChannel) {
    self.channel = channel
    super.init()
    NotificationCenter.default.addObserver(
      self, selector: #selector(storeChanged), name: .EKEventStoreChanged, object: store)
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "calio/device_calendar", binaryMessenger: registrar.messenger())
    let instance = CalioDeviceCalendar(channel: channel)
    channel.setMethodCallHandler { call, result in instance.handle(call, result: result) }
    shared = instance
  }

  @objc private func storeChanged() {
    DispatchQueue.main.async { self.channel.invokeMethod("changed", arguments: nil) }
  }

  private func statusString() -> String {
    let s = EKEventStore.authorizationStatus(for: .event)
    if #available(iOS 17.0, *) {
      switch s {
      case .fullAccess: return "full"
      case .writeOnly: return "writeOnly"
      case .denied: return "denied"
      case .restricted: return "restricted"
      case .notDetermined: return "notDetermined"
      @unknown default: return "unknown"
      }
    } else {
      switch s {
      case .authorized: return "full"
      case .denied: return "denied"
      case .restricted: return "restricted"
      case .notDetermined: return "notDetermined"
      default: return "unknown"
      }
    }
  }

  private func argb(_ cg: CGColor?) -> Int {
    guard let cg = cg, let c = UIColor(cgColor: cg).cgColor.components, c.count >= 3 else { return 0xFF419CF5 }
    let r = Int(c[0] * 255), g = Int(c[1] * 255), b = Int(c[2] * 255)
    return (0xFF << 24) | (r << 16) | (g << 8) | b
  }

  private func ms(_ d: Date?) -> Int? { d.map { Int($0.timeIntervalSince1970 * 1000) } }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "status":
      result(statusString())

    case "requestAccess":
      let done: (Bool, Error?) -> Void = { granted, _ in DispatchQueue.main.async { result(granted) } }
      if #available(iOS 17.0, *) {
        store.requestFullAccessToEvents(completion: done)
      } else {
        store.requestAccess(to: .event, completion: done)
      }

    case "calendars":
      let cals = store.calendars(for: .event).map { c -> [String: Any] in
        [
          "id": c.calendarIdentifier,
          "title": c.title,
          "color": argb(c.cgColor),
          "writable": c.allowsContentModifications,
          "source": c.source?.title ?? "",
          "kind": CalioDeviceCalendar.kind(c),
          "immutable": c.isImmutable || c.isSubscribed,
        ]
      }
      result(cals)

    case "events":
      guard let from = args["from"] as? Int, let to = args["to"] as? Int else {
        result(FlutterError(code: "args", message: "from/to", details: nil)); return
      }
      let ids = args["calendarIds"] as? [String] ?? []
      let cals = store.calendars(for: .event).filter { ids.isEmpty || ids.contains($0.calendarIdentifier) }
      if cals.isEmpty { result([]); return }
      let pred = store.predicateForEvents(
        withStart: Date(timeIntervalSince1970: Double(from) / 1000),
        end: Date(timeIntervalSince1970: Double(to) / 1000),
        calendars: cals)
      let events = store.events(matching: pred).map { e -> [String: Any?] in
        [
          "id": e.eventIdentifier,
          "calendarId": e.calendar.calendarIdentifier,
          "title": e.title ?? "",
          "notes": e.notes,
          "location": e.location,
          "allDay": e.isAllDay,
          "start": ms(e.startDate),
          "end": ms(e.endDate),
          "tz": e.timeZone?.identifier,
          "recurring": e.hasRecurrenceRules,
          // חוק החזרה בפורמט של Calio (לעורך: הצגה, שינוי, "גם הבאים")
          "rrule": CalioDeviceCalendar.calioRule(e),
          "modified": ms(e.lastModifiedDate),
          // התראות האירוע (דקות לפני ההתחלה) - Calio מתריע במקום היומן המקורי
          // יום שלם: אצל אפל ההתראה יחסית לחצות ("יום לפני ב-9:00" = -15 שעות),
          // ב-Calio היא דקות לפני 9:00 של היום - אחרת "יום לפני" הפך ל-18:00
          "alarms": (e.alarms ?? []).map { a -> Int in
            let off = Int(a.relativeOffset / 60)
            return e.isAllDay ? max(0, 540 - off) : max(0, -off)
          },
          // משתתפים (לקריאה בלבד - EventKit לא מאפשר להזמין)
          "attendees": (e.attendees ?? []).map { a -> [String: Any] in
            let status: String
            switch a.participantStatus {
            case .accepted: status = "accepted"
            case .declined: status = "declined"
            case .tentative: status = "tentative"
            default: status = "needsAction"
            }
            let email = a.url.absoluteString.replacingOccurrences(of: "mailto:", with: "")
            return ["e": email, "n": a.name ?? "", "s": status, "me": a.isCurrentUser]
          },
        ]
      }
      result(events)

    case "saveEvent":
      do {
        var event: EKEvent
        if let id = args["id"] as? String, let start = args["occurrenceStart"] as? Int,
           let found = findOccurrence(id: id, startMs: start) {
          event = found
        } else if let id = args["id"] as? String, let found = store.event(withIdentifier: id) {
          event = found
        } else {
          event = EKEvent(eventStore: store)
        }
        // כל הסדרה: עוברים למופע הראשון (event(withIdentifier:) מחזיר אותו) ושומרים
        // ממנו והלאה; שינוי שעה חל באותו הפרש שבין המופע הערוך למקור שלו
        let all = (args["span"] as? String) == "all"
        var shift: TimeInterval = 0
        if all, let id = args["id"] as? String, let first = store.event(withIdentifier: id) {
          if let s = args["start"] as? Int {
            shift = Double(s) / 1000 - event.startDate.timeIntervalSince1970
          }
          event = first
        }
        if let calId = args["calendarId"] as? String, let cal = store.calendar(withIdentifier: calId) {
          event.calendar = cal
        } else if event.calendar == nil {
          event.calendar = store.defaultCalendarForNewEvents
        }
        event.title = args["title"] as? String ?? ""
        event.notes = args["notes"] as? String
        event.location = args["location"] as? String
        event.isAllDay = args["allDay"] as? Bool ?? false
        if all {
          if let s = args["start"] as? Int, let e = args["end"] as? Int {
            let dur = Double(e - s) / 1000
            event.startDate = event.startDate.addingTimeInterval(shift)
            event.endDate = event.startDate.addingTimeInterval(dur)
          }
        } else {
          if let s = args["start"] as? Int { event.startDate = Date(timeIntervalSince1970: Double(s) / 1000) }
          if let e = args["end"] as? Int { event.endDate = Date(timeIntervalSince1970: Double(e) / 1000) }
        }
        // מיקום עם קואורדינטות: מפה וזמן יציאה ביומן של אפל
        if let lat = args["lat"] as? Double, let lon = args["lon"] as? Double {
          let loc = EKStructuredLocation(title: (args["location"] as? String) ?? "")
          loc.geoLocation = CLLocation(latitude: lat, longitude: lon)
          event.structuredLocation = loc
        }
        // חזרה: "" = בלי חזרה; מחרוזת = חוק חדש (שינוי חוק חל על הסדרה מכאן והלאה)
        var future = all || (args["span"] as? String) == "future"
        if let rr = args["rrule"] as? String {
          if rr.isEmpty {
            event.recurrenceRules = nil
          } else if let rule = CalioDeviceCalendar.ekRule(rr, start: event.startDate) {
            event.recurrenceRules = [rule]
          }
          // שינוי חוק באירוע קיים חל על הסדרה מהמופע הזה והלאה
          if args["id"] != nil { future = true }
        }
        try store.save(event, span: future ? .futureEvents : .thisEvent, commit: true)
        result(event.eventIdentifier)
      } catch {
        result(FlutterError(code: "save", message: error.localizedDescription, details: nil))
      }

    // מסך האירוע של אפל - שם אפשר לענות להזמנה (iCloud / Exchange), כי EventKit לא מאפשר לכתוב תשובה
    case "showEvent":
      guard let id = args["id"] as? String else { result(false); return }
      let ev: EKEvent?
      if let start = args["occurrenceStart"] as? Int { ev = findOccurrence(id: id, startMs: start) } else { ev = store.event(withIdentifier: id) }
      guard let e = ev else { result(false); return }
      let vc = EKEventViewController()
      vc.event = e
      vc.allowsEditing = false
      vc.delegate = self
      let nav = UINavigationController(rootViewController: vc)
      var top = UIApplication.shared.connectedScenes
        .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
      while let presented = top?.presentedViewController { top = presented }
      top?.present(nav, animated: true)
      result(true)

    // יומן "Calio" ב-iCloud (או בחשבון ברירת המחדל) - נוצר פעם אחת, מחזיר מזהה
    case "ensureCalendar":
      let title = args["title"] as? String ?? "Calio"
      if let found = store.calendars(for: .event).first(where: { $0.title == title && $0.allowsContentModifications }) {
        result(found.calendarIdentifier); return
      }
      let cal = EKCalendar(for: .event, eventStore: store)
      cal.title = title
      cal.cgColor = CGColor(srgbRed: 0x8E / 255, green: 0x97 / 255, blue: 0xF5 / 255, alpha: 1)
      let icloud = store.sources.first { $0.sourceType == .calDAV && $0.title.lowercased() == "icloud" }
      guard let src = icloud ?? store.defaultCalendarForNewEvents?.source else {
        result(FlutterError(code: "source", message: "לא נמצא חשבון יומן", details: nil)); return
      }
      cal.source = src
      do {
        try store.saveCalendar(cal, commit: true)
        result(cal.calendarIdentifier)
      } catch {
        result(FlutterError(code: "calendar", message: error.localizedDescription, details: nil))
      }

    // שם וצבע של יומן (נכתב גם ביומן של אפל)
    case "updateCalendar":
      guard let id = args["id"] as? String,
            let cal = store.calendar(withIdentifier: id), !cal.isImmutable else { result(false); return }
      if let t = args["title"] as? String, !t.isEmpty { cal.title = t }
      if let c = args["color"] as? Int { cal.cgColor = CalioDeviceCalendar.cgColor(c) }
      do { try store.saveCalendar(cal, commit: true); result(true) } catch { result(false) }

    case "createCalendar":
      let cal = EKCalendar(for: .event, eventStore: store)
      cal.title = args["title"] as? String ?? "יומן"
      if let c = args["color"] as? Int { cal.cgColor = CalioDeviceCalendar.cgColor(c) }
      let icloud = store.sources.first { $0.sourceType == .calDAV && $0.title.lowercased() == "icloud" }
      guard let src = icloud ?? store.defaultCalendarForNewEvents?.source else {
        result(FlutterError(code: "source", message: "לא נמצא חשבון יומן", details: nil)); return
      }
      cal.source = src
      do { try store.saveCalendar(cal, commit: true); result(cal.calendarIdentifier) }
      catch { result(FlutterError(code: "calendar", message: error.localizedDescription, details: nil)) }

    case "deleteCalendar":
      guard let id = args["id"] as? String,
            let cal = store.calendar(withIdentifier: id), !cal.isImmutable else { result(false); return }
      do { try store.removeCalendar(cal, commit: true); result(true) } catch { result(false) }

    case "deleteEvent":
      guard let id = args["id"] as? String else { result(false); return }
      let ev: EKEvent?
      if let start = args["occurrenceStart"] as? Int { ev = findOccurrence(id: id, startMs: start) } else { ev = store.event(withIdentifier: id) }
      guard var e = ev else { result(false); return }
      do {
        let spanArg = args["span"] as? String
        // כל הסדרה: מחיקה מהמופע הראשון והלאה
        if spanArg == "all", let first = store.event(withIdentifier: id) { e = first }
        let span: EKSpan = spanArg == "future" || spanArg == "all" ? .futureEvents : .thisEvent
        try store.remove(e, span: span, commit: true)
        result(true)
      } catch {
        result(FlutterError(code: "delete", message: error.localizedDescription, details: nil))
      }

    // מחיקה מרוכזת: הכל בפעולה אחת - אם משהו נכשל, שום דבר לא נמחק
    case "deleteEvents":
      let items = args["items"] as? [[String: Any]] ?? []
      do {
        for it in items {
          guard let id = it["id"] as? String else { continue }
          let ev: EKEvent?
          if let start = it["occurrenceStart"] as? Int { ev = findOccurrence(id: id, startMs: start) } else { ev = store.event(withIdentifier: id) }
          if let e = ev { try store.remove(e, span: .thisEvent, commit: false) }
        }
        try store.commit()
        result(true)
      } catch {
        store.reset()
        result(FlutterError(code: "delete", message: error.localizedDescription, details: nil))
      }

    // ===== תזכורות (Apple Reminders) - ייבוא משימות =====
    case "remindersRequest":
      let done: (Bool, Error?) -> Void = { granted, _ in DispatchQueue.main.async { result(granted) } }
      if #available(iOS 17.0, *) {
        store.requestFullAccessToReminders(completion: done)
      } else {
        store.requestAccess(to: .reminder, completion: done)
      }

    case "remindersStatus":
      let st = EKEventStore.authorizationStatus(for: .reminder)
      if #available(iOS 17.0, *) {
        result(st == .fullAccess ? "granted" : (st == .notDetermined ? "notDetermined" : "denied"))
      } else {
        result(st == .authorized ? "granted" : (st == .notDetermined ? "notDetermined" : "denied"))
      }

    case "reminders":
      let pred = store.predicateForReminders(in: nil)
      store.fetchReminders(matching: pred) { items in
        let cal = Calendar.current
        let out = (items ?? []).map { r -> [String: Any?] in
          var due: String? = nil
          if let c = r.dueDateComponents, let y = c.year, let m = c.month, let d = c.day {
            due = String(format: "%04d-%02d-%02d", y, m, d)
          }
          _ = cal
          return [
            // מזהה יציב: המזהה המקומי של אפל משתנה אחרי סנכרון iCloud, ואז משימה
            // שנמחקה ב-Calio "חזרה" כמשימה חדשה. lid - המזהה הישן, להמרה.
            "id": self.stableId(r),
            "lid": r.calendarItemIdentifier,
            "title": r.title ?? "",
            "notes": r.notes,
            "due": due,
            "completed": r.isCompleted,
            "completedAt": self.ms(r.completionDate),
            "list": r.calendar?.title ?? "",
            "priority": r.priority,
            "recurring": r.hasRecurrenceRules,
          ]
        }
        DispatchQueue.main.async { result(out) }
      }

    case "reminderSave":
      // יצירה או עדכון של תזכורת באפליקציית התזכורות (סנכרון דו-כיווני)
      let r: EKReminder
      if let id = args["id"] as? String, let old = findReminder(id) {
        r = old
      } else {
        r = EKReminder(eventStore: store)
        guard let cal = store.defaultCalendarForNewReminders() else {
          result(FlutterError(code: "nocal", message: "no reminders list", details: nil)); return
        }
        r.calendar = cal
      }
      r.title = args["title"] as? String ?? ""
      r.notes = args["notes"] as? String
      if let due = args["due"] as? String {
        let p = due.split(separator: "-").compactMap { Int($0) }
        if p.count == 3 { r.dueDateComponents = DateComponents(year: p[0], month: p[1], day: p[2]) }
      } else {
        r.dueDateComponents = nil
      }
      r.isCompleted = args["done"] as? Bool ?? false
      r.priority = (args["priority"] as? Int ?? 0) > 0 ? 1 : 0
      do {
        try store.save(r, commit: true)
        result(self.stableId(r))
      } catch {
        result(FlutterError(code: "save", message: error.localizedDescription, details: nil))
      }

    case "reminderDelete":
      guard let id = args["id"] as? String,
            let r = findReminder(id) else { result(true); return }
      do {
        try store.remove(r, commit: true)
        result(true)
      } catch {
        result(FlutterError(code: "delete", message: error.localizedDescription, details: nil))
      }

    case "reminderSetDone":
      guard let id = args["id"] as? String, let done = args["done"] as? Bool,
            let r = findReminder(id) else {
        result(FlutterError(code: "args", message: "reminder not found", details: nil)); return
      }
      r.isCompleted = done
      do {
        try store.save(r, commit: true)
        result(true)
      } catch {
        result(FlutterError(code: "save", message: error.localizedDescription, details: nil))
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// מזהה תזכורת שלא משתנה בסנכרון (חיצוני), ואם אין - המקומי.
  private func stableId(_ r: EKReminder) -> String {
    if let x = r.calendarItemExternalIdentifier, !x.isEmpty { return "x:" + x }
    return r.calendarItemIdentifier
  }

  /// תזכורת לפי מזהה יציב ("x:...") או מקומי (גרסאות קודמות).
  private func findReminder(_ id: String) -> EKReminder? {
    if id.hasPrefix("x:") {
      return store.calendarItems(withExternalIdentifier: String(id.dropFirst(2)))
        .compactMap { $0 as? EKReminder }.first
    }
    return store.calendarItem(withIdentifier: id) as? EKReminder
  }

  /// מופע מסוים של אירוע חוזר, לפי מזהה ושעת התחלה.
  private func findOccurrence(id: String, startMs: Int) -> EKEvent? {
    guard let base = store.event(withIdentifier: id) else { return nil }
    let start = Date(timeIntervalSince1970: Double(startMs) / 1000)
    let pred = store.predicateForEvents(
      withStart: start.addingTimeInterval(-60), end: start.addingTimeInterval(86400), calendars: [base.calendar])
    return store.events(matching: pred).first { $0.eventIdentifier == id && abs($0.startDate.timeIntervalSince(start)) < 1 }
  }
}


/// זיהוי טקסט בתמונה במכשיר (Vision). ערוץ: calio/ocr, מתודה recognize(bytes) -> טקסט.
enum CalioOcr {
  static func register(_ registrar: FlutterPluginRegistrar) {
    let ch = FlutterMethodChannel(name: "calio/ocr", binaryMessenger: registrar.messenger())
    ch.setMethodCallHandler { call, result in
      guard call.method == "recognize",
        let data = (call.arguments as? FlutterStandardTypedData)?.data,
        let img = UIImage(data: data)?.cgImage
      else {
        result(FlutterMethodNotImplemented)
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.usesLanguageCorrection = true
        var langs = ["en-US"]
        if let supported = try? req.supportedRecognitionLanguages() {
          if supported.contains("he-IL") { langs.insert("he-IL", at: 0) }
          if supported.contains("he") { langs.insert("he", at: 0) }
        }
        req.recognitionLanguages = langs
        if #available(iOS 16.0, *) { req.automaticallyDetectsLanguage = true }
        do {
          try VNImageRequestHandler(cgImage: img, options: [:]).perform([req])
          let lines = (req.results ?? []).compactMap { $0.topCandidates(1).first?.string }
          DispatchQueue.main.async { result(lines.joined(separator: "\n")) }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "ocr", message: error.localizedDescription, details: nil))
          }
        }
      }
    }
  }
}


/// ימי הולדת מאנשי הקשר. ערוץ: calio/contacts, מתודה birthdays -> [{id,name,year?,month,day}] או nil.
enum CalioContacts {
  static let store = CNContactStore()

  static func register(_ registrar: FlutterPluginRegistrar) {
    let ch = FlutterMethodChannel(name: "calio/contacts", binaryMessenger: registrar.messenger())
    ch.setMethodCallHandler { call, result in
      if call.method == "pick" { ContactPicker.shared.pick(result); return }
      guard call.method == "birthdays" else { result(FlutterMethodNotImplemented); return }
      store.requestAccess(for: .contacts) { ok, _ in
        guard ok else { DispatchQueue.main.async { result(nil) }; return }
        DispatchQueue.global(qos: .userInitiated).async {
          var out: [[String: Any]] = []
          let keys = [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactNicknameKey,
                      CNContactBirthdayKey] as [CNKeyDescriptor]
          let req = CNContactFetchRequest(keysToFetch: keys)
          try? store.enumerateContacts(with: req) { c, _ in
            guard let b = c.birthday, let m = b.month, let d = b.day else { return }
            var name = [c.givenName, c.familyName].filter { !$0.isEmpty }.joined(separator: " ")
            if name.isEmpty { name = c.nickname }
            var row: [String: Any] = ["id": c.identifier, "name": name, "month": m, "day": d]
            if let y = b.year, y > 1800 { row["year"] = y }
            out.append(row)
          }
          DispatchQueue.main.async { result(out) }
        }
      }
    }
  }
}


/// בחירת איש קשר (לקישור לאירוע): {name, phone}
final class ContactPicker: NSObject, CNContactPickerDelegate {
  static let shared = ContactPicker()
  private var result: FlutterResult?

  func pick(_ r: @escaping FlutterResult) {
    result = r
    let p = CNContactPickerViewController()
    p.delegate = self
    p.displayedPropertyKeys = [CNContactPhoneNumbersKey]
    var top = UIApplication.shared.connectedScenes
      .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
    while let presented = top?.presentedViewController { top = presented }
    top?.present(p, animated: true)
  }

  func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
    var name = [contact.givenName, contact.familyName].filter { !$0.isEmpty }.joined(separator: " ")
    if name.isEmpty { name = contact.nickname }
    let phone = contact.phoneNumbers.first?.value.stringValue
    result?(["name": name, "phone": phone as Any])
    result = nil
  }

  func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
    result?(nil)
    result = nil
  }
}


// אותו מבנה מוגדר גם בהרחבת הווידג׳ט (CalioWidget.swift) - השמות חייבים להיות זהים.
@available(iOS 16.1, *)
struct CalioNextEventAttributes: ActivityAttributes {
  public struct ContentState: Codable, Hashable {
    var title: String
    var start: Date
    var end: Date
    var location: String
  }
}

/// ערוץ calio/live: show {title,start,end,location} / end.
enum CalioLiveActivity {
  static func register(_ registrar: FlutterPluginRegistrar) {
    let ch = FlutterMethodChannel(name: "calio/live", binaryMessenger: registrar.messenger())
    ch.setMethodCallHandler { call, result in
      guard #available(iOS 16.2, *) else { result(false); return }
      switch call.method {
      case "show":
        guard let a = call.arguments as? [String: Any],
          let title = a["title"] as? String,
          let s = a["start"] as? Double, let e = a["end"] as? Double
        else { result(false); return }
        let state = CalioNextEventAttributes.ContentState(
          title: title, start: Date(timeIntervalSince1970: s / 1000),
          end: Date(timeIntervalSince1970: e / 1000),
          location: a["location"] as? String ?? "")
        Task {
          let content = ActivityContent(state: state, staleDate: state.end)
          if let cur = Activity<CalioNextEventAttributes>.activities.first {
            await cur.update(content)
          } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            _ = try? Activity.request(attributes: CalioNextEventAttributes(), content: content)
          }
          result(true)
        }
      case "end":
        Task {
          for a in Activity<CalioNextEventAttributes>.activities {
            await a.end(nil, dismissalPolicy: .immediate)
          }
          result(true)
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}


/// ערוץ calio/location: current -> {lat,lon}; syncRegions [{id,lat,lon,radius,enter,title,body}].
/// הגעה/יציאה מאזור -> התראה מקומית (גם כשהאפליקציה סגורה).
final class CalioLocation: NSObject, CLLocationManagerDelegate {
  static let shared = CalioLocation()
  private let manager = CLLocationManager()
  private var pending: [FlutterResult] = []
  private var pendingRegions: [[String: Any]]?
  private let store = UserDefaults.standard
  private let prefix = "calio.geo."

  func start() {
    manager.delegate = self
    manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
  }

  func register(_ registrar: FlutterPluginRegistrar) {
    let ch = FlutterMethodChannel(name: "calio/location", binaryMessenger: registrar.messenger())
    ch.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      switch call.method {
      case "current":
        self.pending.append(result)
        if self.manager.authorizationStatus == .notDetermined {
          self.manager.requestWhenInUseAuthorization()
        } else {
          self.manager.requestLocation()
        }
      case "syncRegions":
        let list = (call.arguments as? [[String: Any]]) ?? []
        self.apply(list)
        result(true)
      // כתובת -> קואורדינטות (Apple, בלי מפתח): {lat, lon} או nil
      case "geocode":
        let address = ((call.arguments as? [String: Any])?["address"] as? String) ?? ""
        guard !address.isEmpty else { result(nil); return }
        CLGeocoder().geocodeAddressString(
          // עדיפות לישראל: "האוזר" לבד לא יימצא בחו״ל
          address,
          in: CLCircularRegion(
            center: CLLocationCoordinate2D(latitude: 31.6, longitude: 34.9),
            radius: 250_000, identifier: "il"),
          preferredLocale: Locale(identifier: "he_IL")) { marks, _ in
          DispatchQueue.main.async {
            guard let c = marks?.first?.location?.coordinate else { result(nil); return }
            result(["lat": c.latitude, "lon": c.longitude])
          }
        }
      // זמן נסיעה מהמיקום הנוכחי ליעד (Apple Maps, בלי מפתח): דקות, או nil
      case "eta":
        let a = (call.arguments as? [String: Any]) ?? [:]
        let req = MKDirections.Request()
        req.source = MKMapItem.forCurrentLocation()
        switch a["mode"] as? String {
        case "transit": req.transportType = .transit
        case "walk": req.transportType = .walking
        default: req.transportType = .automobile
        }
        if let ms = a["arrival"] as? Int {
          req.arrivalDate = Date(timeIntervalSince1970: Double(ms) / 1000)
        }
        let go: (MKMapItem) -> Void = { dest in
          req.destination = dest
          MKDirections(request: req).calculateETA { resp, _ in
            DispatchQueue.main.async {
              result(resp.map { Int(($0.expectedTravelTime / 60).rounded(.up)) })
            }
          }
        }
        if let lat = a["lat"] as? Double, let lon = a["lon"] as? Double {
          go(MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon))))
        } else if let address = a["address"] as? String, !address.isEmpty {
          CLGeocoder().geocodeAddressString(
          // עדיפות לישראל: "האוזר" לבד לא יימצא בחו״ל
          address,
          in: CLCircularRegion(
            center: CLLocationCoordinate2D(latitude: 31.6, longitude: 34.9),
            radius: 250_000, identifier: "il"),
          preferredLocale: Locale(identifier: "he_IL")) { marks, _ in
            guard let m = marks?.first else { DispatchQueue.main.async { result(nil) }; return }
            go(MKMapItem(placemark: MKPlacemark(placemark: m)))
          }
        } else {
          result(nil)
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func apply(_ list: [[String: Any]]) {
    for r in manager.monitoredRegions where r.identifier.hasPrefix(prefix) {
      manager.stopMonitoring(for: r)
    }
    guard !list.isEmpty else { return }
    let status = manager.authorizationStatus
    if status != .authorizedAlways {
      pendingRegions = list
      manager.requestAlwaysAuthorization()
      if status != .authorizedWhenInUse { return }
    }
    for item in list.prefix(20) {
      guard let id = item["id"] as? String,
        let lat = item["lat"] as? Double, let lon = item["lon"] as? Double
      else { continue }
      let radius = min((item["radius"] as? Double) ?? 200, manager.maximumRegionMonitoringDistance)
      let region = CLCircularRegion(
        center: CLLocationCoordinate2D(latitude: lat, longitude: lon),
        radius: radius, identifier: prefix + id)
      let enter = (item["enter"] as? Bool) ?? true
      region.notifyOnEntry = enter
      region.notifyOnExit = !enter
      store.set(["title": item["title"] as? String ?? "Calio",
                 "body": item["body"] as? String ?? ""], forKey: prefix + id)
      manager.startMonitoring(for: region)
    }
  }

  func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
    if !pending.isEmpty,
      m.authorizationStatus == .authorizedWhenInUse || m.authorizationStatus == .authorizedAlways {
      m.requestLocation()
    } else if !pending.isEmpty, m.authorizationStatus == .denied || m.authorizationStatus == .restricted {
      pending.forEach { $0(nil) }
      pending.removeAll()
    }
    if let list = pendingRegions, m.authorizationStatus == .authorizedAlways {
      pendingRegions = nil
      apply(list)
    }
  }

  func locationManager(_ m: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let l = locations.last else { return }
    pending.forEach { $0(["lat": l.coordinate.latitude, "lon": l.coordinate.longitude]) }
    pending.removeAll()
  }

  func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
    pending.forEach { $0(nil) }
    pending.removeAll()
  }

  private func notify(_ region: CLRegion) {
    guard region.identifier.hasPrefix(prefix),
      let info = store.dictionary(forKey: region.identifier) else { return }
    let c = UNMutableNotificationContent()
    c.title = info["title"] as? String ?? "Calio"
    c.body = info["body"] as? String ?? ""
    c.sound = .default
    UNUserNotificationCenter.current().add(
      UNNotificationRequest(identifier: region.identifier + "." + UUID().uuidString,
                            content: c, trigger: nil))
  }

  func locationManager(_ m: CLLocationManager, didEnterRegion region: CLRegion) { notify(region) }
  func locationManager(_ m: CLLocationManager, didExitRegion region: CLRegion) { notify(region) }
}


// MARK: - Siri וקיצורים

/// "מה יש לי היום ב-Calio": מקריא את אירועי היום מהעותק שהאפליקציה שומרת.
@available(iOS 16.0, *)
struct CalioTodayIntent: AppIntent {
  static var title: LocalizedStringResource = "מה יש לי היום"
  static var description = IntentDescription("האירועים של היום ב-Calio")

  func perform() async throws -> some IntentResult & ProvidesDialog {
    struct Ev: Decodable { let t: String; let s: Double; let a: Bool }
    struct Snap: Decodable { let events: [Ev] }
    let cal = Calendar.current
    let fmt = DateFormatter()
    fmt.locale = Locale(identifier: "he")
    fmt.dateFormat = "HH:mm"
    var lines: [String] = []
    if let json = UserDefaults.standard.string(forKey: "calio.snapshot"),
       let snap = try? JSONDecoder().decode(Snap.self, from: Data(json.utf8)) {
      for e in snap.events {
        let d = Date(timeIntervalSince1970: e.s)
        guard cal.isDateInToday(d) || (e.a && d < Date()) else { continue }
        lines.append(e.a ? e.t : "\(e.t) ב-\(fmt.string(from: d))")
      }
    }
    let text = lines.isEmpty ? "אין אירועים היום" : "היום: " + lines.prefix(6).joined(separator: ", ")
    return .result(dialog: IntentDialog(stringLiteral: text))
  }
}

/// "אירוע חדש ב-Calio": פותח את עורך האירוע.
@available(iOS 16.0, *)
struct CalioNewEventIntent: AppIntent {
  static var title: LocalizedStringResource = "אירוע חדש"
  static var openAppWhenRun = true

  @MainActor
  func perform() async throws -> some IntentResult {
    CalioOpenFile.handleAction("new_event")
    return .result()
  }
}

/// "תוסיף ל-Calio": Siri שואלת "מה להוסיף?", והמשפט נכנס כהוספה מהירה
/// ("פגישה מחר בחמש") - אותו פענוח כמו בשורה בתחתית החודש.
@available(iOS 16.0, *)
struct CalioQuickAddIntent: AppIntent {
  static var title: LocalizedStringResource = "הוספה מהירה"
  static var openAppWhenRun = true

  @Parameter(title: "מה להוסיף", requestValueDialog: IntentDialog("מה להוסיף?"))
  var text: String

  @MainActor
  func perform() async throws -> some IntentResult {
    CalioOpenFile.handleAction("quick:" + text)
    return .result()
  }
}

/// "משימה חדשה ב-Calio"
@available(iOS 16.0, *)
struct CalioNewTaskIntent: AppIntent {
  static var title: LocalizedStringResource = "משימה חדשה"
  static var openAppWhenRun = true

  @MainActor
  func perform() async throws -> some IntentResult {
    CalioOpenFile.handleAction("new_task")
    return .result()
  }
}

@available(iOS 16.0, *)
struct CalioShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(intent: CalioTodayIntent(),
                phrases: ["מה יש לי היום ב-\(.applicationName)",
                          "מה יש היום ב-\(.applicationName)",
                          "What's on today in \(.applicationName)"],
                shortTitle: "מה יש לי היום", systemImageName: "calendar")
    AppShortcut(intent: CalioNewEventIntent(),
                phrases: ["אירוע חדש ב-\(.applicationName)",
                          "הוסף אירוע ב-\(.applicationName)",
                          "New event in \(.applicationName)"],
                shortTitle: "אירוע חדש", systemImageName: "calendar.badge.plus")
    AppShortcut(intent: CalioQuickAddIntent(),
                phrases: ["תוסיף ל\(.applicationName)",
                          "תוסיף ב-\(.applicationName)",
                          "הוספה מהירה ב-\(.applicationName)",
                          "Add to \(.applicationName)"],
                shortTitle: "הוספה מהירה", systemImageName: "text.badge.plus")
    AppShortcut(intent: CalioNewTaskIntent(),
                phrases: ["משימה חדשה ב-\(.applicationName)",
                          "New task in \(.applicationName)"],
                shortTitle: "משימה חדשה", systemImageName: "checklist")
  }
}
