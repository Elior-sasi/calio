import AppIntents
import EventKit
import SwiftUI
import WidgetKit

// ווידג׳טים של Calio (סעיף 9): תאריך עברי, זמני שבת, האירוע הבא.
// מחושבים בווידג׳ט עצמו - בלי שרת ובלי שיתוף נתונים עם האפליקציה.

private let periwinkle = Color(red: 0x92 / 255, green: 0x95 / 255, blue: 0xF5 / 255)
private let candleColor = Color(red: 1.0, green: 0xB5 / 255, blue: 0x47 / 255)
private let havdalahColor = Color(red: 0x8E / 255, green: 0x9B / 255, blue: 1.0)
private let chipText = Color(red: 0x11 / 255, green: 0x13 / 255, blue: 0x18 / 255)

/// רקע הווידג׳ט: כחול-לילה במצב כהה, תכלכל במצב בהיר (כמו האפליקציה).
private func widgetBg(_ scheme: ColorScheme) -> Color {
  scheme == .dark
    ? Color(red: 0x1C / 255, green: 0x24 / 255, blue: 0x38 / 255)
    : Color(red: 0xEA / 255, green: 0xEF / 255, blue: 0xFA / 255)
}

/// צבע טקסט קריא על צבע צ׳יפ (שחור או לבן לפי בהירות).
private func textOn(_ c: CGColor?) -> Color {
  guard let c = c, let comps = c.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil)?.components, comps.count >= 3 else { return chipText }
  func lin(_ v: CGFloat) -> CGFloat { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
  let l = 0.2126 * lin(comps[0]) + 0.7152 * lin(comps[1]) + 0.0722 * lin(comps[2])
  return l > 0.18 ? chipText : .white
}

/// צ׳יפ צבעוני כמו בלוח החודש של האפליקציה.
private struct Chip: View {
  let text: String
  let bg: Color
  let fg: Color
  var body: some View {
    Text(text)
      .font(.caption).bold()
      .lineLimit(1)
      .foregroundStyle(fg)
      .padding(.horizontal, 6).padding(.vertical, 3)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(RoundedRectangle(cornerRadius: 6).fill(bg))
  }
}

private func dayNumber(_ d: Date) -> String { String(Calendar.current.component(.day, from: d)) }

private func weekdayName(_ d: Date) -> String {
  let f = DateFormatter()
  f.locale = Locale(identifier: "he")
  f.dateFormat = "EEEE"
  return f.string(from: d)
}

/// תאריך עברי קצר בלי שנה: י״ח בכסלו
private func hebrewDayMonth(_ d: Date) -> String {
  let f = DateFormatter()
  f.calendar = Calendar(identifier: .hebrew)
  f.locale = Locale(identifier: "he_IL@calendar=hebrew;numbers=hebr")
  f.setLocalizedDateFormatFromTemplate("dMMMM")
  return f.string(from: d)
}

private func hebrewDate(_ d: Date) -> String {
  let f = DateFormatter()
  f.calendar = Calendar(identifier: .hebrew)
  // ספרות עבריות: י״ח בכסלו תשפ״ז
  f.locale = Locale(identifier: "he_IL@calendar=hebrew;numbers=hebr")
  f.dateStyle = .long
  return f.string(from: d)
}

private func weekdayGregorian(_ d: Date) -> String {
  let f = DateFormatter()
  f.locale = Locale(identifier: "he")
  f.dateFormat = "EEEE, d בMMMM"
  return f.string(from: d)
}

private func hhmm(_ d: Date, _ tz: TimeZone = .current) -> String {
  let f = DateFormatter()
  f.locale = Locale(identifier: "he")
  f.timeZone = tz
  f.dateFormat = "HH:mm"
  return f.string(from: d)
}

private func nextMidnight(after d: Date) -> Date {
  Calendar.current.nextDate(after: d, matching: DateComponents(hour: 0, minute: 0), matchingPolicy: .nextTime) ?? d.addingTimeInterval(3600)
}

// MARK: - תאריך עברי

struct DateEntry: TimelineEntry {
  let date: Date
}

struct DateProvider: TimelineProvider {
  func placeholder(in context: Context) -> DateEntry { DateEntry(date: Date()) }
  func getSnapshot(in context: Context, completion: @escaping (DateEntry) -> Void) { completion(DateEntry(date: Date())) }
  func getTimeline(in context: Context, completion: @escaping (Timeline<DateEntry>) -> Void) {
    let now = Date()
    completion(Timeline(entries: [DateEntry(date: now)], policy: .after(nextMidnight(after: now))))
  }
}

struct HebrewDateView: View {
  @Environment(\.widgetFamily) var family
  let entry: DateEntry
  var body: some View {
    switch family {
    case .accessoryInline:
      Text(hebrewDate(entry.date))
    case .accessoryRectangular:
      VStack(alignment: .leading) {
        Text(hebrewDate(entry.date)).font(.headline)
        Text(weekdayGregorian(entry.date)).font(.caption)
      }
    case .systemMedium:
      // רחב: לוח צבעוני עם התאריך + לוח חודש מיני (סגנון ג׳)
      HStack(spacing: 12) {
        dateBlock
          .padding(12)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
          .background(RoundedRectangle(cornerRadius: 16).fill(periwinkle))
        MiniMonth(today: entry.date)
      }
      .environment(\.layoutDirection, .rightToLeft)
    default:
      // קטן: סגנון "צבעוני"
      dateBlock
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(\.layoutDirection, .rightToLeft)
    }
  }

  /// יום בשבוע וחודש לועזי, מספר גדול, ותאריך עברי מלא - בלי כפילות.
  var dateBlock: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text("\(weekdayName(entry.date)) · \(gregorianMonth(entry.date))")
        .font(.caption).bold().lineLimit(1).minimumScaleFactor(0.8)
      Text(dayNumber(entry.date))
        .font(.system(size: 46, weight: .semibold, design: .rounded))
        .minimumScaleFactor(0.6)
      Spacer(minLength: 0)
      Text(hebrewDate(entry.date)).font(.caption).bold().lineLimit(1).minimumScaleFactor(0.7)
    }
    .foregroundStyle(chipText)
    .accessibilityElement(children: .combine)
  }
}

private func gregorianMonth(_ d: Date) -> String {
  let f = DateFormatter()
  f.locale = Locale(identifier: "he")
  f.dateFormat = "LLLL"
  return f.string(from: d)
}

struct HebrewDateWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "CalioHebrewDate", provider: DateProvider()) { entry in
      HebrewDateView(entry: entry).containerBackground(for: .widget) { DateWidgetBg() }
    }
    .configurationDisplayName("תאריך עברי")
    .description("התאריך העברי והלועזי של היום.")
    .supportedFamilies([.systemSmall, .systemMedium, .accessoryInline, .accessoryRectangular])
  }
}

// MARK: - זמני שבת

enum CityOption: String, AppEnum {
  case jerusalem, telAviv, haifa, beerSheva, bneiBrak, petahTikva, ashdod, netanya, safed, eilat

  static var typeDisplayRepresentation: TypeDisplayRepresentation = "יישוב"
  static var caseDisplayRepresentations: [CityOption: DisplayRepresentation] = [
    .jerusalem: "ירושלים", .telAviv: "תל אביב-יפו", .haifa: "חיפה", .beerSheva: "באר שבע",
    .bneiBrak: "בני ברק", .petahTikva: "פתח תקווה", .ashdod: "אשדוד", .netanya: "נתניה",
    .safed: "צפת", .eilat: "אילת",
  ]

  var coords: (Double, Double) {
    switch self {
    case .jerusalem: return (31.7683, 35.2137)
    case .telAviv: return (32.0853, 34.7818)
    case .haifa: return (32.7940, 34.9896)
    case .beerSheva: return (31.2518, 34.7913)
    case .bneiBrak: return (32.0807, 34.8338)
    case .petahTikva: return (32.0840, 34.8878)
    case .ashdod: return (31.8014, 34.6435)
    case .netanya: return (32.3215, 34.8532)
    case .safed: return (32.9646, 35.4960)
    case .eilat: return (29.5577, 34.9519)
    }
  }

  var name: String { String(localized: Self.caseDisplayRepresentations[self]!.title) }
}

struct ShabbatConfig: WidgetConfigurationIntent {
  static var title: LocalizedStringResource = "זמני שבת"
  @Parameter(title: "יישוב", default: .jerusalem) var city: CityOption
  @Parameter(title: "דקות לפני השקיעה", default: 30) var minutes: Int
}

/// NOAA - אותו אלגוריתם כמו lib/domain/zmanim.dart. מחזיר דקות UTC מחצות UTC.
enum Noaa {
  static func rad(_ d: Double) -> Double { d * .pi / 180 }
  static func deg(_ r: Double) -> Double { r * 180 / .pi }

  static func sunPos(_ t: Double) -> (Double, Double) {
    let l0 = (280.46646 + t * (36000.76983 + t * 0.0003032)).truncatingRemainder(dividingBy: 360)
    let m = 357.52911 + t * (35999.05029 - 0.0001537 * t)
    let e = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
    let c = sin(rad(m)) * (1.914602 - t * (0.004817 + 0.000014 * t)) + sin(rad(2 * m)) * (0.019993 - 0.000101 * t) + sin(rad(3 * m)) * 0.000289
    let omega = 125.04 - 1934.136 * t
    let app = l0 + c - 0.00569 - 0.00478 * sin(rad(omega))
    let eps0 = 23 + (26 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60) / 60
    let eps = eps0 + 0.00256 * cos(rad(omega))
    let decl = asin(sin(rad(eps)) * sin(rad(app)))
    let y = pow(tan(rad(eps) / 2), 2)
    let eq = 4 * deg(y * sin(2 * rad(l0)) - 2 * e * sin(rad(m)) + 4 * e * y * sin(rad(m)) * cos(2 * rad(l0)) - 0.5 * y * y * sin(4 * rad(l0)) - 1.25 * e * e * sin(2 * rad(m)))
    return (decl, eq)
  }

  /// זמן שבו השמש בזנית נתונה אחר הצהריים, לתאריך (שנה/חודש/יום).
  static func sunsetLike(year: Int, month: Int, day: Int, lat: Double, lon: Double, zenith: Double) -> Date? {
    var comps = DateComponents()
    comps.year = year; comps.month = month; comps.day = day
    var utcCal = Calendar(identifier: .gregorian)
    utcCal.timeZone = TimeZone(identifier: "UTC")!
    guard let midnight = utcCal.date(from: comps) else { return nil }
    let jd = midnight.timeIntervalSince1970 / 86400 + 2440587.5
    var est = 720 - 4 * lon
    for _ in 0..<3 {
      let t = (jd + est / 1440 - 2451545) / 36525
      let (decl, eq) = sunPos(t)
      let cosH = cos(rad(zenith)) / (cos(rad(lat)) * cos(decl)) - tan(rad(lat)) * tan(decl)
      if cosH < -1 || cosH > 1 { return nil }
      est = 720 - 4 * (lon - deg(acos(cosH))) - eq
    }
    return midnight.addingTimeInterval(est * 60)
  }
}

struct ShabbatEntry: TimelineEntry {
  let date: Date
  let city: String
  let candle: Date?
  let havdalah: Date?
}

struct ShabbatProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> ShabbatEntry {
    ShabbatEntry(date: Date(), city: "ירושלים", candle: nil, havdalah: nil)
  }

  func snapshot(for configuration: ShabbatConfig, in context: Context) async -> ShabbatEntry {
    entry(configuration, now: Date())
  }

  func timeline(for configuration: ShabbatConfig, in context: Context) async -> Timeline<ShabbatEntry> {
    let now = Date()
    return Timeline(entries: [entry(configuration, now: now)], policy: .after(nextMidnight(after: now)))
  }

  func entry(_ c: ShabbatConfig, now: Date) -> ShabbatEntry {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Asia/Jerusalem")!
    // יום שישי הקרוב (או היום, אם שישי), ושבת שאחריו
    let weekday = cal.component(.weekday, from: now) // 1=ראשון ... 6=שישי, 7=שבת
    let toFriday = weekday == 7 ? -1 : (6 - weekday)
    let friday = cal.date(byAdding: .day, value: toFriday, to: now)!
    let saturday = cal.date(byAdding: .day, value: 1, to: friday)!
    let (lat, lon) = c.city.coords
    func parts(_ d: Date) -> (Int, Int, Int) {
      let x = cal.dateComponents([.year, .month, .day], from: d)
      return (x.year!, x.month!, x.day!)
    }
    let f = parts(friday), s = parts(saturday)
    let sunset = Noaa.sunsetLike(year: f.0, month: f.1, day: f.2, lat: lat, lon: lon, zenith: 90.833)
    let tzeit = Noaa.sunsetLike(year: s.0, month: s.1, day: s.2, lat: lat, lon: lon, zenith: 98.5)
    let candle = sunset.map { $0.addingTimeInterval(Double(-c.minutes * 60)) }
    // הבדלה מעוגלת כלפי מעלה לדקה
    let hav = tzeit.map { Date(timeIntervalSince1970: (($0.timeIntervalSince1970 / 60).rounded(.up)) * 60) }
    return ShabbatEntry(date: now, city: c.city.name, candle: candle, havdalah: hav)
  }
}

struct ShabbatView: View {
  @Environment(\.widgetFamily) var family
  let entry: ShabbatEntry
  let tz = TimeZone(identifier: "Asia/Jerusalem")!

  var body: some View {
    let candle = entry.candle.map { hhmm($0, tz) } ?? "-"
    let hav = entry.havdalah.map { hhmm($0, tz) } ?? "-"
    switch family {
    case .accessoryInline:
      Text("כניסה \(candle) · יציאה \(hav)")
    case .accessoryRectangular:
      VStack(alignment: .leading) {
        Text("שבת · \(entry.city)").font(.caption)
        Text("הדלקה \(candle)").font(.headline)
        Text("הבדלה \(hav)").font(.headline)
      }
    default:
      VStack(alignment: .leading, spacing: 6) {
        Text("שבת · \(entry.city)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
        Spacer(minLength: 0)
        HStack(spacing: 6) {
          Image(systemName: "flame.fill")
          Text("הדלקה").font(.subheadline)
          Spacer(minLength: 2)
          Text(candle).font(.title3).bold()
        }
        .foregroundStyle(chipText)
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10).fill(candleColor))
        HStack(spacing: 6) {
          Image(systemName: "sparkles")
          Text("הבדלה").font(.subheadline)
          Spacer(minLength: 2)
          Text(hav).font(.title3).bold()
        }
        .foregroundStyle(chipText)
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10).fill(havdalahColor))
      }
      .accessibilityElement(children: .combine)
      .environment(\.layoutDirection, .rightToLeft)
    }
  }
}

struct ShabbatWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: "CalioShabbat", intent: ShabbatConfig.self, provider: ShabbatProvider()) { entry in
      ShabbatView(entry: entry).containerBackground(for: .widget) { WidgetBg() }
    }
    .configurationDisplayName("זמני שבת")
    .description("הדלקת נרות והבדלה לשבת הקרובה. לחיצה ארוכה ← עריכה לבחירת יישוב.")
    .supportedFamilies([.systemSmall, .systemMedium, .accessoryInline, .accessoryRectangular])
  }
}

// MARK: - האירוע הבא

struct EventsEntry: TimelineEntry {
  let date: Date
  let events: [(title: String, start: Date, allDay: Bool, color: CGColor?)]
  let authorized: Bool
}

struct EventsProvider: TimelineProvider {
  func placeholder(in context: Context) -> EventsEntry { EventsEntry(date: Date(), events: [], authorized: true) }
  func getSnapshot(in context: Context, completion: @escaping (EventsEntry) -> Void) { completion(load()) }
  func getTimeline(in context: Context, completion: @escaping (Timeline<EventsEntry>) -> Void) {
    let e = load()
    let next = Date().addingTimeInterval(30 * 60)
    completion(Timeline(entries: [e], policy: .after(next)))
  }

  func load() -> EventsEntry {
    let now = Date()
    let status = EKEventStore.authorizationStatus(for: .event)
    guard status == .fullAccess else { return EventsEntry(date: now, events: [], authorized: false) }
    let store = EKEventStore()
    let end = now.addingTimeInterval(2 * 86400)
    let pred = store.predicateForEvents(withStart: now, end: end, calendars: nil)
    let evs = store.events(matching: pred)
      .filter { $0.endDate > now }
      .sorted { $0.startDate < $1.startDate }
      .prefix(4)
      .map { (title: $0.title ?? "", start: $0.startDate!, allDay: $0.isAllDay, color: $0.calendar.cgColor) }
    return EventsEntry(date: now, events: Array(evs), authorized: true)
  }
}

struct EventsView: View {
  @Environment(\.widgetFamily) var family
  let entry: EventsEntry
  var body: some View {
    if !entry.authorized {
      Text("פתח את Calio וחבר את יומני האייפון").font(.caption).multilineTextAlignment(.center)
    } else if entry.events.isEmpty {
      Text("אין אירועים קרובים").font(.subheadline).foregroundStyle(.secondary)
    } else if family == .accessoryRectangular || family == .accessoryInline {
      let e = entry.events[0]
      VStack(alignment: .leading) {
        Text(e.title).font(.headline).lineLimit(1)
        Text(e.allDay ? "כל היום" : hhmm(e.start)).font(.caption)
      }
    } else if family == .systemMedium {
      // סגנון "חודש מיני": לוח החודש לצד האירועים
      HStack(alignment: .top, spacing: 12) {
        MiniMonth(today: entry.date)
        eventChips(max: 4)
      }
      .environment(\.layoutDirection, .rightToLeft)
    } else {
      VStack(alignment: .leading, spacing: 4) {
        Text(Calendar.current.isDateInToday(entry.events[0].start) ? "היום" : "בקרוב")
          .font(.caption).foregroundStyle(.secondary)
        eventChips(max: 3)
      }
      .environment(\.layoutDirection, .rightToLeft)
    }
  }

  @ViewBuilder
  func eventChips(max: Int) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      ForEach(Array(entry.events.prefix(max).enumerated()), id: \.offset) { _, e in
        let bg = e.color.map { Color(cgColor: $0) } ?? periwinkle
        Chip(text: e.allDay ? e.title : "\(hhmm(e.start)) \(e.title)", bg: bg, fg: textOn(e.color))
          .accessibilityLabel("\(e.title), \(e.allDay ? "כל היום" : hhmm(e.start))")
      }
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// קטן: כולו בצבע ההדגשה; רחב: רקע רגיל ועליו לוח צבעוני.
private struct DateWidgetBg: View {
  @Environment(\.widgetFamily) var family
  @Environment(\.colorScheme) var scheme
  var body: some View {
    if family == .systemMedium { widgetBg(scheme) } else { periwinkle }
  }
}

private struct WidgetBg: View {
  @Environment(\.colorScheme) var scheme
  var body: some View { widgetBg(scheme) }
}

/// לוח חודש קטן: ראשון מימין, היום מסומן.
private struct MiniMonth: View {
  let today: Date
  var body: some View {
    let cal = Calendar(identifier: .gregorian)
    let comps = cal.dateComponents([.year, .month], from: today)
    let first = cal.date(from: comps)!
    let days = cal.range(of: .day, in: .month, for: today)!.count
    let lead = cal.component(.weekday, from: first) - 1 // 0 = ראשון
    let todayNum = cal.component(.day, from: today)
    let cells: [Int] = Array(repeating: 0, count: lead) + Array(1...days)
    let f: DateFormatter = {
      let f = DateFormatter(); f.locale = Locale(identifier: "he"); f.dateFormat = "LLLL"; return f
    }()
    VStack(alignment: .leading, spacing: 3) {
      Text("\(f.string(from: today)) · \(hebrewDayMonth(today))")
        .font(.caption2).bold().foregroundStyle(periwinkle).lineLimit(1).minimumScaleFactor(0.7)
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 7), spacing: 1) {
        ForEach(Array(cells.enumerated()), id: \.offset) { _, n in
          Text(n == 0 ? "" : "\(n)")
            .font(.system(size: 9, weight: n == todayNum ? .bold : .regular))
            .frame(maxWidth: .infinity, minHeight: 11)
            .foregroundStyle(n == todayNum ? chipText : .primary)
            .background(Circle().fill(n == todayNum ? periwinkle : .clear))
        }
      }
    }
    .frame(maxWidth: .infinity)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("לוח \(f.string(from: today)), היום \(todayNum)")
  }
}

struct NextEventsWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "CalioNextEvents", provider: EventsProvider()) { entry in
      EventsView(entry: entry).containerBackground(for: .widget) { WidgetBg() }
    }
    .configurationDisplayName("האירועים הבאים")
    .description("האירועים הקרובים מיומני האייפון.")
    .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
  }
}

@main
struct CalioWidgets: WidgetBundle {
  var body: some Widget {
    HebrewDateWidget()
    ShabbatWidget()
    NextEventsWidget()
  }
}
