import ActivityKit
import AppIntents
import EventKit
import SwiftUI
import UIKit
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

// MARK: - נתונים מ-Calio (תיקייה משותפת). אם אין - נופלים ליומני האייפון.

struct SnapEvent: Decodable {
  let id: String
  let t: String
  let s: Double // התחלה (שניות)
  let e: Double // סוף
  let a: Bool // כל היום
  let c: Int? // צבע ARGB
  var start: Date { Date(timeIntervalSince1970: s) }
  var end: Date { Date(timeIntervalSince1970: e) }
  var cgColor: CGColor? {
    guard let c = c else { return nil }
    let v = UInt32(truncatingIfNeeded: c)
    return CGColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                   blue: CGFloat(v & 0xFF) / 255, alpha: 1)
  }
}

struct WidgetSnapshot: Decodable {
  let events: [SnapEvent]
  let countdowns: [SnapEvent]
  var tasksToday: Int? = nil
  /// החודש הנוכחי והבא לווידג׳ט החודש (צ׳יפים כמו בלוח של Calio)
  var months: [SnapMonth]? = nil
}

struct SnapChip: Decodable {
  let t: String
  let c: Int?
  var color: Color? {
    guard let c = c else { return nil }
    let v = UInt32(truncatingIfNeeded: c)
    return Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255,
                 blue: Double(v & 0xFF) / 255)
  }
}

struct SnapDay: Decodable {
  let d: Int
  let h: String
  let `in`: Bool
  let ev: [SnapChip]
  let n: Int
}

struct SnapMonth: Decodable {
  let y: Int
  let m: Int
  let title: String
  let heb: String
  let days: [SnapDay]
}

func loadSnapshot() -> WidgetSnapshot? {
  guard let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.eliorsasi.calio"),
        let d = try? Data(contentsOf: dir.appendingPathComponent("widget.json")) else { return nil }
  return try? JSONDecoder().decode(WidgetSnapshot.self, from: d)
}

/// צ׳יפ צבעוני כמו בלוח החודש של האפליקציה.
private struct Chip: View {
  let text: String
  let bg: Color
  let fg: Color
  /// מדבקה של Calio בתחילת הצ׳יפ (כמו באפליקציה)
  var sticker: UIImage? = nil
  var body: some View {
    HStack(spacing: 3) {
      if let st = sticker {
        Image(uiImage: st).resizable().frame(width: 15, height: 15).accessibilityHidden(true)
      }
      Text(text)
    }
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
  var shabbat: ShabbatEntry? = nil
  var parasha: String? = nil
  var theme: ThemeOption = .system
}

/// ווידג׳ט התאריך משתמש באותה הגדרה כמו ווידג׳ט השבת (יישוב ודקות לפני השקיעה).
struct DateProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> DateEntry { DateEntry(date: Date()) }
  func snapshot(for configuration: ShabbatConfig, in context: Context) async -> DateEntry {
    make(configuration, Date())
  }
  func timeline(for configuration: ShabbatConfig, in context: Context) async -> Timeline<DateEntry> {
    let now = Date()
    let e = make(configuration, now)
    // רענון בחצות, ואחרי הדלקת הנרות / ההבדלה (כדי להחליף את השעה המוצגת)
    var next = nextMidnight(after: now)
    for t in [e.shabbat?.candle, e.shabbat?.havdalah].compactMap({ $0 }) where t > now && t < next {
      next = t.addingTimeInterval(60)
    }
    return Timeline(entries: [e], policy: .after(next))
  }
  func make(_ c: ShabbatConfig, _ now: Date) -> DateEntry {
    guard c.showShabbat else { return DateEntry(date: now, theme: c.theme) }
    let sh = ShabbatProvider().entry(c, now: now)
    return DateEntry(date: now, shabbat: sh, parasha: sh.havdalah.flatMap { Parasha.on($0) }, theme: c.theme)
  }
}

struct HebrewDateView: View {
  @Environment(\.widgetFamily) var family
  let entry: DateEntry
  let tz = TimeZone(identifier: "Asia/Jerusalem")!
  /// צבע ההדגשה; על רקע צבעוני - טקסט כהה
  var accent: Color { entry.theme == .accent ? chipText : periwinkle }

  var body: some View {
    switch family {
    case .accessoryInline:
      Text(hebrewDate(entry.date))
    case .accessoryCircular:
      // מסך הנעילה (עיגול): היום בחודש והתאריך העברי
      VStack(spacing: 0) {
        Text(dayNumber(entry.date)).font(.title2).bold()
        Text(hebrewDayMonth(entry.date)).font(.system(size: 9)).lineLimit(1).minimumScaleFactor(0.5)
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("\(weekdayGregorian(entry.date)), \(hebrewDate(entry.date))")
    case .accessoryRectangular:
      VStack(alignment: .leading) {
        Text(hebrewDate(entry.date)).font(.headline)
        Text(weekdayGregorian(entry.date)).font(.caption)
      }
    case .systemMedium:
      // רחב: תאריך | שבת (פרשה, הדלקה והבדלה)
      HStack(alignment: .top, spacing: 14) {
        VStack(alignment: .leading, spacing: 2) {
          Text(weekdayName(entry.date)).font(.subheadline).bold().foregroundStyle(accent)
          Text(dayNumber(entry.date))
            .font(.system(size: 44, weight: .semibold, design: .rounded)).minimumScaleFactor(0.6)
          Text(gregorianMonth(entry.date)).font(.caption).foregroundStyle(.secondary)
          Spacer(minLength: 0)
          Text(hebrewDate(entry.date)).font(.subheadline).bold().foregroundStyle(accent)
            .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        VStack(alignment: .leading, spacing: 6) {
          if let p = entry.parasha {
            Text("פרשת \(p)").font(.subheadline).bold().lineLimit(1).minimumScaleFactor(0.7)
          }
          if let sh = entry.shabbat {
            Text("\(sh.city)").font(.caption).foregroundStyle(.secondary)
            timeChip("הדלקה", sh.candle, candleColor, "flame.fill")
            timeChip("הבדלה", sh.havdalah, havdalahColor, "sparkles")
          }
          Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .environment(\.layoutDirection, .rightToLeft)
    default:
      // קטן: כהה עם הדגשה (4) + שבת (3)
      VStack(alignment: .leading, spacing: 2) {
        Text("\(weekdayName(entry.date)) · \(hebrewDayMonth(entry.date))")
          .font(.caption).bold().foregroundStyle(accent).lineLimit(1).minimumScaleFactor(0.7)
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Text(dayNumber(entry.date))
            .font(.system(size: 38, weight: .semibold, design: .rounded)).minimumScaleFactor(0.6)
          Text(gregorianMonth(entry.date)).font(.caption).foregroundStyle(.secondary)
            .lineLimit(1).minimumScaleFactor(0.7)
        }
        Spacer(minLength: 0)
        if let sh = entry.shabbat {
          // לפני כניסת שבת: הדלקה; בשבת עצמה: הבדלה
          if let c = sh.candle, entry.date < c {
            timeChip("הדלקה", c, candleColor, "flame.fill")
          } else {
            timeChip("הבדלה", sh.havdalah, havdalahColor, "sparkles")
          }
        }
        if let p = entry.parasha {
          Text("פרשת \(p)").font(.caption).bold().lineLimit(1).minimumScaleFactor(0.7)
            .padding(.top, 2)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .environment(\.layoutDirection, .rightToLeft)
    }
  }

  func timeChip(_ label: String, _ t: Date?, _ color: Color, _ icon: String) -> some View {
    HStack(spacing: 4) {
      Image(systemName: icon).font(.caption2)
      Text(label).font(.caption).bold()
      Spacer(minLength: 2)
      Text(t.map { hhmm($0, tz) } ?? "-").font(.subheadline).bold()
    }
    .foregroundStyle(chipText)
    .padding(.horizontal, 8).padding(.vertical, 4)
    .background(RoundedRectangle(cornerRadius: 8).fill(color))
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
    AppIntentConfiguration(kind: "CalioHebrewDate.v2", intent: ShabbatConfig.self, provider: DateProvider()) { entry in
      HebrewDateView(entry: entry).themed(entry.theme)
        .containerBackground(for: .widget) { ThemedBg(theme: entry.theme) }
    }
    .configurationDisplayName("תאריך עברי ושבת")
    .description("התאריך העברי, פרשת השבוע וזמני השבת. לחיצה ארוכה ← עריכה לבחירת יישוב.")
    .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryInline, .accessoryRectangular])
  }
}

/// פרשת השבוע (מנהג ארץ ישראל) - אותו אלגוריתם כמו lib/domain/parasha.dart.
/// כל התאריכים העבריים מחושבים יחסית לראש השנה (חודש תשרי בלוח העברי של iOS),
/// כך שאין תלות במספור חודשי אדר.
enum Parasha {
  static let names = ["בראשית", "נח", "לך לך", "וירא", "חיי שרה", "תולדות", "ויצא", "וישלח", "וישב", "מקץ",
    "ויגש", "ויחי", "שמות", "וארא", "בא", "בשלח", "יתרו", "משפטים", "תרומה", "תצוה",
    "כי תשא", "ויקהל", "פקודי", "ויקרא", "צו", "שמיני", "תזריע", "מצורע", "אחרי מות", "קדושים",
    "אמור", "בהר", "בחוקותי", "במדבר", "נשא", "בהעלותך", "שלח", "קורח", "חוקת", "בלק",
    "פינחס", "מטות", "מסעי", "דברים", "ואתחנן", "עקב", "ראה", "שופטים", "כי תצא", "כי תבוא",
    "נצבים", "וילך", "האזינו"]
  static let vayakhel = 21, tzav = 24, tazria = 26, achrei = 28, behar = 31, chukat = 38,
    matot = 41, devarim = 43, vaetchanan = 44, nitzavim = 50
  static let orderLeap = [matot, vayakhel, tazria, achrei, behar, chukat]
  static let orderRegular = [vayakhel, tazria, achrei, matot, behar, chukat]

  static var heb: Calendar { var c = Calendar(identifier: .hebrew); c.timeZone = TimeZone(identifier: "UTC")!; return c }
  /// מספר יום (ימים מ-1970, לפי תאריך מקומי בישראל)
  static func dayNo(_ d: Date) -> Int {
    var g = Calendar(identifier: .gregorian); g.timeZone = TimeZone(identifier: "Asia/Jerusalem")!
    let c = g.dateComponents([.year, .month, .day], from: d)
    var u = Calendar(identifier: .gregorian); u.timeZone = TimeZone(identifier: "UTC")!
    let x = u.date(from: DateComponents(year: c.year, month: c.month, day: c.day, hour: 12))!
    return Int((x.timeIntervalSince1970 / 86400).rounded(.down))
  }
  static func isShabbat(_ n: Int) -> Bool { (n + 4) % 7 == 6 } // 1.1.1970 = חמישי
  static func hebYear(_ n: Int) -> Int {
    heb.component(.year, from: Date(timeIntervalSince1970: Double(n) * 86400 + 43200))
  }
  /// ראש השנה של שנה עברית
  static func rh(_ y: Int) -> Int {
    var comps = heb.dateComponents([.era], from: Date())
    comps.year = y; comps.month = 1; comps.day = 1; comps.hour = 12
    let d = heb.date(from: comps)!
    return Int((d.timeIntervalSince1970 / 86400).rounded(.down))
  }

  static func holyOrMoed(_ n: Int) -> Bool {
    let y = hebYear(n)
    let r = rh(y), next = rh(y + 1)
    let t = n - r
    if t == 0 || t == 1 || t == 9 || (t >= 14 && t <= 21) { return true }
    let pesach = next - 163
    if n >= pesach && n <= pesach + 6 { return true }
    if n == next - 113 { return true } // שבועות
    return false
  }

  nonisolated(unsafe) static var cache: [Int: [Int: String]] = [:]

  static func on(_ date: Date) -> String? {
    let n = dayNo(date)
    guard isShabbat(n) else { return nil }
    let y = hebYear(n)
    let cy = n >= rh(y) + 22 ? y : y - 1
    if cache[cy] == nil { cache[cy] = cycle(cy) }
    return cache[cy]?[n]
  }

  static func assign(_ first: Int, _ last: Int, _ slots: Int, _ joins: Set<Int>) -> [String]? {
    var out: [String] = []; var i = first
    while i < last {
      if joins.contains(i) { out.append("\(names[i])-\(names[i + 1])"); i += 2 }
      else { out.append(names[i]); i += 1 }
    }
    return out.count == slots ? out : nil
  }

  static func combos(_ items: [Int], _ k: Int, _ start: Int = 0) -> [[Int]] {
    if k == 0 { return [[]] }
    var res: [[Int]] = []
    if start > items.count - k { return res }
    for i in start...(items.count - k) {
      for rest in combos(items, k - 1, i + 1) { res.append([items[i]] + rest) }
    }
    return res
  }

  static func cycle(_ y: Int) -> [Int: String] {
    let start = rh(y) + 22, end = rh(y + 1) + 22
    let leap = rh(y + 1) - rh(y) > 380
    let pesach = rh(y + 1) - 163
    var tisha = rh(y + 1) - 51
    if isShabbat(tisha) { tisha += 1 }
    var all: [Int] = []
    var r = start
    while !isShabbat(r) { r += 1 }
    while r < end { if !holyOrMoed(r) { all.append(r) }; r += 7 }
    guard let dev = all.last(where: { $0 < tisha }), let prePesach = all.last(where: { $0 < pesach }) else { return [:] }
    var res: [Int: String] = [:]
    let slotsA = all.filter { $0 < dev }
    let k = devarim - slotsA.count
    let order = leap ? orderLeap : orderRegular
    if k >= 0 && k <= order.count {
      for combo in combos(order, k) {
        guard let a = assign(0, devarim, slotsA.count, Set(combo)) else { continue }
        let m = Dictionary(uniqueKeysWithValues: zip(slotsA, a))
        if !leap && m[prePesach] != names[tzav] { continue }
        res.merge(m) { $1 }
        break
      }
    }
    res[dev] = names[devarim]
    let slotsB = all.filter { $0 > dev }
    if let b = assign(vaetchanan, names.count, slotsB.count, [nitzavim]) ?? assign(vaetchanan, names.count, slotsB.count, []) {
      res.merge(Dictionary(uniqueKeysWithValues: zip(slotsB, b))) { $1 }
    }
    return res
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
  @Parameter(title: "ערכת צבעים", default: .system) var theme: ThemeOption
  @Parameter(title: "להציג פרשה וזמני שבת", default: true) var showShabbat: Bool
}

/// ערכת צבעים לכל ווידג׳ט (iOS לא מאפשר רקע שקוף - רק כהה/בהיר/צבעוני).
enum ThemeOption: String, AppEnum {
  case system, dark, light, accent
  static var typeDisplayRepresentation: TypeDisplayRepresentation = "ערכת צבעים"
  static var caseDisplayRepresentations: [ThemeOption: DisplayRepresentation] = [
    .system: "לפי הטלפון", .dark: "כהה", .light: "בהיר", .accent: "צבעוני",
  ]
}

/// רקע וצבע טקסט לפי ערכת הצבעים שנבחרה.
struct ThemedBg: View {
  let theme: ThemeOption
  @Environment(\.colorScheme) var scheme
  var body: some View {
    switch theme {
    case .system: widgetBg(scheme)
    case .dark: widgetBg(.dark)
    case .light: widgetBg(.light)
    case .accent: periwinkle
    }
  }
}

extension View {
  /// כופה מצב כהה/בהיר על התוכן כדי שהטקסט יהיה קריא על הרקע שנבחר.
  @ViewBuilder func themed(_ t: ThemeOption) -> some View {
    switch t {
    case .system: self
    case .dark: self.environment(\.colorScheme, .dark)
    case .light, .accent: self.environment(\.colorScheme, .light)
    }
  }
}

/// יומן מהאייפון לבחירה בהגדרות ווידג׳ט האירועים.
struct CalendarEntity: AppEntity {
  let id: String
  let title: String
  static var typeDisplayRepresentation: TypeDisplayRepresentation = "יומן"
  var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)") }
  static var defaultQuery = CalendarQuery()
}

struct CalendarQuery: EntityQuery {
  func all() -> [CalendarEntity] {
    EKEventStore().calendars(for: .event).map { CalendarEntity(id: $0.calendarIdentifier, title: $0.title) }
  }
  func entities(for identifiers: [String]) async throws -> [CalendarEntity] {
    all().filter { identifiers.contains($0.id) }
  }
  func suggestedEntities() async throws -> [CalendarEntity] { all() }
}

struct EventsConfig: WidgetConfigurationIntent {
  static var title: LocalizedStringResource = "האירועים הבאים"
  @Parameter(title: "ערכת צבעים", default: .system) var theme: ThemeOption
  @Parameter(title: "יומנים (ריק = כולם)") var calendars: [CalendarEntity]?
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
  var theme: ThemeOption = .system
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
    var e = ShabbatEntry(date: now, city: c.city.name, candle: candle, havdalah: hav)
    e.theme = c.theme
    return e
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
    AppIntentConfiguration(kind: "CalioShabbat.v2", intent: ShabbatConfig.self, provider: ShabbatProvider()) { entry in
      ShabbatView(entry: entry).themed(entry.theme)
        .containerBackground(for: .widget) { ThemedBg(theme: entry.theme) }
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
  var theme: ThemeOption = .system
}

struct EventsProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> EventsEntry { EventsEntry(date: Date(), events: [], authorized: true) }
  func snapshot(for configuration: EventsConfig, in context: Context) async -> EventsEntry { load(configuration) }
  func timeline(for configuration: EventsConfig, in context: Context) async -> Timeline<EventsEntry> {
    Timeline(entries: [load(configuration)], policy: .after(Date().addingTimeInterval(30 * 60)))
  }

  func load(_ c: EventsConfig) -> EventsEntry {
    let now = Date()
    // בלי בחירת יומנים: האירועים של Calio עצמה (כולל Google, חגים ואירועים מקומיים)
    if (c.calendars ?? []).isEmpty, let snap = loadSnapshot() {
      let evs = snap.events.filter { $0.end > now }.prefix(4)
        .map { (title: $0.t, start: $0.start, allDay: $0.a, color: $0.cgColor) }
      return EventsEntry(date: now, events: Array(evs), authorized: true, theme: c.theme)
    }
    let status = EKEventStore.authorizationStatus(for: .event)
    guard status == .fullAccess else { return EventsEntry(date: now, events: [], authorized: false, theme: c.theme) }
    let store = EKEventStore()
    let end = now.addingTimeInterval(2 * 86400)
    // יומנים שנבחרו בהגדרות הווידג׳ט (ריק = כולם)
    let ids = Set((c.calendars ?? []).map { $0.id })
    let cals = ids.isEmpty ? nil : store.calendars(for: .event).filter { ids.contains($0.calendarIdentifier) }
    let pred = store.predicateForEvents(withStart: now, end: end, calendars: cals)
    let evs = store.events(matching: pred)
      .filter { $0.endDate > now }
      .sorted { $0.startDate < $1.startDate }
      .prefix(4)
      .map { (title: $0.title ?? "", start: $0.startDate!, allDay: $0.isAllDay, color: $0.calendar.cgColor) }
    return EventsEntry(date: now, events: Array(evs), authorized: true, theme: c.theme)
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
    } else if family == .accessoryCircular {
      // מסך הנעילה (עיגול): שעת האירוע הבא
      let e = entry.events[0]
      VStack(spacing: 0) {
        Image(systemName: "calendar")
        Text(e.allDay ? "היום" : hhmm(e.start)).font(.caption).bold().minimumScaleFactor(0.6)
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("\(e.title), \(e.allDay ? "כל היום" : hhmm(e.start))")
    } else if family == .accessoryInline {
      let e = entry.events[0]
      Text(e.allDay ? e.title : "\(hhmm(e.start)) \(e.title)")
    } else if family == .accessoryRectangular {
      let e = entry.events[0]
      VStack(alignment: .leading) {
        Text(widgetSticker(e.title).1).font(.headline).lineLimit(1)
        Text(e.allDay ? "כל היום" : hhmm(e.start)).font(.caption)
      }
    } else if family == .systemMedium {
      // סגנון "חודש מיני": לוח החודש לצד האירועים
      HStack(alignment: .top, spacing: 12) {
        MiniMonth(today: entry.date, accent: entry.theme == .accent ? chipText : periwinkle)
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
        let (st, name) = widgetSticker(e.title)
        Chip(text: e.allDay ? name : "\(hhmm(e.start)) \(name)", bg: bg, fg: textOn(e.color), sticker: st)
          .accessibilityLabel("\(name), \(e.allDay ? "כל היום" : hhmm(e.start))")
      }
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

private struct WidgetBg: View {
  @Environment(\.colorScheme) var scheme
  var body: some View { widgetBg(scheme) }
}

/// לוח חודש קטן: ראשון מימין, היום מסומן.
private struct MiniMonth: View {
  let today: Date
  var accent: Color = periwinkle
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
        .font(.caption2).bold().foregroundStyle(accent).lineLimit(1).minimumScaleFactor(0.7)
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 7), spacing: 1) {
        ForEach(Array(cells.enumerated()), id: \.offset) { _, n in
          Text(n == 0 ? "" : "\(n)")
            .font(.system(size: 9, weight: n == todayNum ? .bold : .regular))
            .frame(maxWidth: .infinity, minHeight: 11)
            .foregroundStyle(n == todayNum ? chipText : .primary)
            .background(Circle().fill(n == todayNum ? (accent == chipText ? Color.white : periwinkle) : .clear))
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
    AppIntentConfiguration(kind: "CalioNextEvents.v2", intent: EventsConfig.self, provider: EventsProvider()) { entry in
      EventsView(entry: entry).themed(entry.theme)
        .containerBackground(for: .widget) { ThemedBg(theme: entry.theme) }
    }
    .configurationDisplayName("האירועים הבאים")
    .description("האירועים הקרובים מיומני האייפון.")
    .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
  }
}

// MARK: - ספירה לאחור (כמו בסמסונג): אירוע מיומני האייפון, או שם ותאריך ידניים

/// אירוע מהשנה הקרובה ביומני האייפון, לבחירה בהגדרות הווידג׳ט.
struct UpcomingEventEntity: AppEntity {
  let id: String // מזהה|זמן התחלה
  let title: String
  let start: Date
  static var typeDisplayRepresentation: TypeDisplayRepresentation = "אירוע"
  var displayRepresentation: DisplayRepresentation {
    let f = DateFormatter(); f.locale = Locale(identifier: "he"); f.dateFormat = "d.M.yy"
    return DisplayRepresentation(title: "\(title)", subtitle: "\(f.string(from: start))")
  }
  static var defaultQuery = UpcomingEventQuery()
}

struct UpcomingEventQuery: EntityStringQuery {
  func all() -> [UpcomingEventEntity] {
    // אירועים שסומנו ב-Calio כ"ספירה לאחור" - ראשונים
    let calio = (loadSnapshot()?.countdowns ?? []).map {
      UpcomingEventEntity(id: "calio:\($0.id)|\(Int($0.s))", title: $0.t, start: $0.start)
    }
    return calio + iphoneEvents()
  }

  func iphoneEvents() -> [UpcomingEventEntity] {
    guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [] }
    let store = EKEventStore()
    let now = Date()
    let pred = store.predicateForEvents(withStart: now, end: now.addingTimeInterval(366 * 86400), calendars: nil)
    var seen = Set<String>()
    return store.events(matching: pred)
      .sorted { $0.startDate < $1.startDate }
      .compactMap { e -> UpcomingEventEntity? in
        let key = "\(e.eventIdentifier ?? "")|\(Int(e.startDate.timeIntervalSince1970))"
        guard seen.insert(key).inserted else { return nil }
        return UpcomingEventEntity(id: key, title: e.title ?? "", start: e.startDate)
      }
  }
  func entities(for identifiers: [String]) async throws -> [UpcomingEventEntity] {
    // גם אירוע שכבר עבר (ספירה קדימה) - לפי הזמן שבמזהה
    identifiers.compactMap { id in
      if let e = all().first(where: { $0.id == id }) { return e }
      let parts = id.split(separator: "|")
      guard parts.count == 2, let t = Double(parts[1]) else { return nil }
      let key = String(parts[0])
      let title = key.hasPrefix("calio:") ? "" : (EKEventStore().event(withIdentifier: key)?.title ?? "")
      return UpcomingEventEntity(id: id, title: title, start: Date(timeIntervalSince1970: t))
    }
  }
  func entities(matching string: String) async throws -> [UpcomingEventEntity] {
    all().filter { $0.title.localizedCaseInsensitiveContains(string) }
  }
  func suggestedEntities() async throws -> [UpcomingEventEntity] { Array(all().prefix(60)) }
}

struct CountdownConfig: WidgetConfigurationIntent {
  static var title: LocalizedStringResource = "ספירה לאחור"
  @Parameter(title: "אירוע מהיומן") var event: UpcomingEventEntity?
  @Parameter(title: "או שם") var name: String?
  @Parameter(title: "ותאריך") var date: Date?
  @Parameter(title: "לכלול את יום האירוע (מ-1)", default: false) var includeDay: Bool
  @Parameter(title: "ערכת צבעים", default: .system) var theme: ThemeOption
}

struct CountdownEntry: TimelineEntry {
  let date: Date
  let title: String
  let target: Date?
  var includeDay = false
  var theme: ThemeOption = .system

  /// ימים עד האירוע (שלילי = עבר), לפי ימים קלנדריים.
  var days: Int? {
    guard let t = target else { return nil }
    let cal = Calendar.current
    let n = cal.dateComponents([.day], from: cal.startOfDay(for: date), to: cal.startOfDay(for: t)).day ?? 0
    return n + (includeDay ? (n >= 0 ? 1 : -1) : 0)
  }
  var phrase: String {
    guard let n = days else { return "בחר אירוע בהגדרות" }
    if n == 0 { return "היום" }
    if n == 1 { return "מחר" }
    if n > 0 { return "עוד \(n) ימים" }
    return n == -1 ? "אתמול" : "לפני \(-n) ימים"
  }
}

struct CountdownProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> CountdownEntry {
    CountdownEntry(date: Date(), title: "יום הולדת", target: Date().addingTimeInterval(12 * 86400))
  }
  func snapshot(for c: CountdownConfig, in context: Context) async -> CountdownEntry { make(c) }
  func timeline(for c: CountdownConfig, in context: Context) async -> Timeline<CountdownEntry> {
    Timeline(entries: [make(c)], policy: .after(nextMidnight(after: Date())))
  }
  func make(_ c: CountdownConfig) -> CountdownEntry {
    var title = (c.name?.isEmpty == false ? c.name : nil) ?? c.event?.title ?? ""
    var target = c.event?.start ?? c.date
    // בלי הגדרה: האירוע הקרוב שסומן ב-Calio כ"ספירה לאחור"
    if target == nil, let next = loadSnapshot()?.countdowns
      .first(where: { $0.start >= Calendar.current.startOfDay(for: Date()) }) {
      title = next.t
      target = next.start
    }
    return CountdownEntry(date: Date(), title: title, target: target, includeDay: c.includeDay, theme: c.theme)
  }
}

struct CountdownView: View {
  @Environment(\.widgetFamily) var family
  let entry: CountdownEntry
  var body: some View {
    let n = entry.days
    switch family {
    case .accessoryInline:
      Text("\(entry.title) · \(entry.phrase)")
    case .accessoryCircular:
      VStack(spacing: 0) {
        Text(n.map { "\(abs($0))" } ?? "-").font(.title2).bold().minimumScaleFactor(0.5)
        Text(n.map { $0 >= 0 ? "ימים" : "עברו" } ?? "").font(.caption2)
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("\(entry.title), \(entry.phrase)")
    case .accessoryRectangular:
      VStack(alignment: .leading) {
        Text(entry.title).font(.headline).lineLimit(1)
        Text(entry.phrase).font(.body)
      }
      .accessibilityElement(children: .combine)
    default:
      VStack(spacing: 4) {
        Text(entry.title).font(.headline).lineLimit(2).multilineTextAlignment(.center)
        if let n = n, abs(n) > 1 {
          Text("\(abs(n))").font(.system(size: 44, weight: .bold)).foregroundStyle(periwinkle)
            .minimumScaleFactor(0.5)
          Text(n > 0 ? "ימים נותרו" : "ימים עברו").font(.caption).foregroundStyle(.secondary)
        } else {
          Text(entry.phrase).font(.title).bold().foregroundStyle(periwinkle)
        }
      }
      .environment(\.layoutDirection, .rightToLeft)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("\(entry.title), \(entry.phrase)")
    }
  }
}

struct CountdownWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: "CalioCountdown.v2", intent: CountdownConfig.self, provider: CountdownProvider()) { entry in
      CountdownView(entry: entry).themed(entry.theme)
        .containerBackground(for: .widget) { ThemedBg(theme: entry.theme) }
    }
    .configurationDisplayName("ספירה לאחור")
    .description("כמה ימים נשארו לאירוע שבחרת.")
    .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
  }
}

// MARK: - "היום" למסך הנעילה: תאריך עברי, כמה אירועים ומשימות, והאירוע הבא
// עם ספירה חיה ("בעוד 25 דקות") - כמו "לוח הזמנים של היום" בסמסונג.

struct TodayEntry: TimelineEntry {
  let date: Date
  let eventsToday: Int
  let tasksToday: Int?
  let next: (title: String, start: Date, allDay: Bool)?
}

struct TodayProvider: TimelineProvider {
  func placeholder(in context: Context) -> TodayEntry {
    TodayEntry(date: Date(), eventsToday: 3, tasksToday: 2,
               next: ("פגישה", Date().addingTimeInterval(1500), false))
  }
  func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
    completion(load(Date()))
  }
  func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
    let now = Date()
    let e = load(now)
    // רענון: כשהאירוע הבא מתחיל, ובחצות
    var next = nextMidnight(after: now)
    if let s = e.next?.start, s > now, s < next { next = s.addingTimeInterval(60) }
    completion(Timeline(entries: [e], policy: .after(next)))
  }

  func load(_ now: Date) -> TodayEntry {
    let cal = Calendar.current
    let end = cal.startOfDay(for: now).addingTimeInterval(86400)
    if let snap = loadSnapshot() {
      let today = snap.events.filter { $0.start < end && $0.end > cal.startOfDay(for: now) }
      let nx = snap.events.first { !$0.a && $0.end > now }
      return TodayEntry(date: now, eventsToday: today.count, tasksToday: snap.tasksToday,
                        next: nx.map { ($0.t, $0.start, $0.a) })
    }
    guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
      return TodayEntry(date: now, eventsToday: 0, tasksToday: nil, next: nil)
    }
    let store = EKEventStore()
    let evs = store.events(matching: store.predicateForEvents(
      withStart: cal.startOfDay(for: now), end: now.addingTimeInterval(2 * 86400), calendars: nil))
      .sorted { $0.startDate < $1.startDate }
    let count = evs.filter { $0.startDate < end }.count
    let nx = evs.first { !$0.isAllDay && $0.endDate > now }
    return TodayEntry(date: now, eventsToday: count, tasksToday: nil,
                      next: nx.map { ($0.title ?? "", $0.startDate, false) })
  }
}

struct TodayView: View {
  @Environment(\.widgetFamily) var family
  let entry: TodayEntry
  var summary: String {
    var parts = [hebrewDayMonth(entry.date)]
    parts.append(entry.eventsToday == 0 ? "אין אירועים" : (entry.eventsToday == 1 ? "אירוע אחד" : "\(entry.eventsToday) אירועים"))
    if let t = entry.tasksToday, t > 0 { parts.append(t == 1 ? "משימה אחת" : "\(t) משימות") }
    return parts.joined(separator: " · ")
  }
  var body: some View {
    if family == .accessoryInline {
      Text(summary)
    } else {
      VStack(alignment: .leading, spacing: 1) {
        Text(summary).font(.caption).lineLimit(1).minimumScaleFactor(0.8)
        if let n = entry.next {
          Text(n.title).font(.headline).lineLimit(1)
          if n.start > entry.date {
            // ספירה חיה - מתעדכנת לבד בלי רענון של הווידג׳ט
            (Text("בעוד ") + Text(n.start, style: .relative) + Text(" · \(hhmm(n.start))"))
              .font(.caption).lineLimit(1)
          } else {
            Text("עכשיו · \(hhmm(n.start))").font(.caption)
          }
        } else {
          Text("אין עוד אירועים היום").font(.caption).foregroundStyle(.secondary)
        }
      }
      .environment(\.layoutDirection, .rightToLeft)
      .accessibilityElement(children: .combine)
    }
  }
}

struct TodayWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "CalioToday.v2", provider: TodayProvider()) { entry in
      TodayView(entry: entry)
        .containerBackground(for: .widget) { Color.clear }
    }
    .configurationDisplayName("היום")
    .description("התאריך העברי, כמה אירועים ומשימות יש היום, והאירוע הבא.")
    .supportedFamilies([.accessoryRectangular, .accessoryInline])
  }
}


// MARK: - ווידג׳טים בעיצוב Calio: פס סגול למעלה, צבעי האפליקציה (כהה/בהיר)

/// צבעי Calio: פס סגול (בהיר יותר במצב כהה), רקע כחול-לילה / לבן.
private struct CalioPalette {
  let scheme: ColorScheme
  var bar: Color { scheme == .dark ? Color(red: 0x8E / 255, green: 0x87 / 255, blue: 0xF0 / 255)
                                   : Color(red: 0x53 / 255, green: 0x4A / 255, blue: 0xB7 / 255) }
  var onBar: Color { scheme == .dark ? Color(red: 0x15 / 255, green: 0x18 / 255, blue: 0x27 / 255) : .white }
  var bg: Color { scheme == .dark ? Color(red: 0x1B / 255, green: 0x1F / 255, blue: 0x30 / 255) : .white }
  var accent: Color { scheme == .dark ? Color(red: 0xAF / 255, green: 0xA9 / 255, blue: 0xEC / 255)
                                      : Color(red: 0x53 / 255, green: 0x4A / 255, blue: 0xB7 / 255) }
}

private struct CalioBg: View {
  @Environment(\.colorScheme) var scheme
  var body: some View { CalioPalette(scheme: scheme).bg }
}

/// הפס העליון: טקסט מימין, ואופציונלית טקסט משמאל.
private struct CalioBar: View {
  @Environment(\.colorScheme) var scheme
  let title: String
  var trailing: String? = nil
  var body: some View {
    let p = CalioPalette(scheme: scheme)
    HStack {
      Text(title).lineLimit(1).minimumScaleFactor(0.7)
      Spacer(minLength: 4)
      if let t = trailing { Text(t).lineLimit(1) }
    }
    .font(.caption).bold()
    .foregroundStyle(p.onBar)
    .padding(.horizontal, 12).padding(.vertical, 6)
    .frame(maxWidth: .infinity)
    .background(p.bar)
    .accessibilityElement(children: .combine)
  }
}

private func hebrewDayOnly(_ d: Date) -> String {
  let f = DateFormatter()
  f.calendar = Calendar(identifier: .hebrew)
  f.locale = Locale(identifier: "he_IL@calendar=hebrew;numbers=hebr")
  f.setLocalizedDateFormatFromTemplate("d")
  return f.string(from: d)
}

private func hebrewMonthOnly(_ d: Date) -> String {
  let f = DateFormatter()
  f.calendar = Calendar(identifier: .hebrew)
  f.locale = Locale(identifier: "he_IL@calendar=hebrew")
  f.dateFormat = "MMMM"
  return f.string(from: d)
}

private func gregorianDayMonth(_ d: Date) -> String {
  let f = DateFormatter()
  f.locale = Locale(identifier: "he")
  f.dateFormat = "d בMMMM"
  return f.string(from: d)
}

private func gregorianShort(_ d: Date) -> String {
  let f = DateFormatter()
  f.locale = Locale(identifier: "he")
  f.dateFormat = "d בMMM"
  return f.string(from: d)
}

/// אירועי היום מהנתונים של Calio (כולל חגים ו-Google), לפי שעה.
private func todayEvents(_ now: Date) -> [SnapEvent] {
  let cal = Calendar.current
  let start = cal.startOfDay(for: now)
  let end = start.addingTimeInterval(86400)
  let evs = loadSnapshot()?.events ?? []
  return evs.filter { $0.start < end && $0.end > start && ($0.a || $0.end > now || cal.isDateInToday($0.start)) }
    .sorted { ($0.a ? 0 : 1, $0.s) < ($1.a ? 0 : 1, $1.s) }
}

private func eventLine(_ e: SnapEvent) -> String {
  e.a ? e.t : "\(e.t) \(hhmm(e.start))"
}

private struct EventChipRow: View {
  let e: SnapEvent
  var body: some View {
    let bg = e.cgColor.map { Color(cgColor: $0) } ?? periwinkle
    HStack(spacing: 4) {
      Text(e.t).lineLimit(1)
      Spacer(minLength: 2)
      if !e.a { Text(hhmm(e.start)) }
    }
    .font(.caption).bold()
    .foregroundStyle(textOn(e.cgColor ?? UIColor(periwinkle).cgColor))
    .padding(.horizontal, 6).padding(.vertical, 2)
    .background(RoundedRectangle(cornerRadius: 5).fill(bg))
    .accessibilityLabel(e.a ? e.t : "\(e.t) ב-\(hhmm(e.start))")
  }
}

struct CalioDayEntry: TimelineEntry {
  let date: Date
  let events: [SnapEvent]
}

struct CalioDayProvider: TimelineProvider {
  func placeholder(in context: Context) -> CalioDayEntry { CalioDayEntry(date: Date(), events: []) }
  func getSnapshot(in context: Context, completion: @escaping (CalioDayEntry) -> Void) {
    completion(CalioDayEntry(date: Date(), events: todayEvents(Date())))
  }
  func getTimeline(in context: Context, completion: @escaping (Timeline<CalioDayEntry>) -> Void) {
    let now = Date()
    let evs = todayEvents(now)
    // מתעדכן בחצות, ואחרי סוף כל אירוע של היום
    var next = nextMidnight(after: now)
    for e in evs where !e.a && e.end > now && e.end < next { next = e.end.addingTimeInterval(30); break }
    completion(Timeline(entries: [CalioDayEntry(date: now, events: evs)], policy: .after(next)))
  }
}

/// קטן: תאריך עברי גדול ("כ״ה"), מתחת התאריך הלועזי.
struct CalioHebrewBigView: View {
  @Environment(\.colorScheme) var scheme
  let entry: CalioDayEntry
  var body: some View {
    VStack(spacing: 0) {
      CalioBar(title: "\(weekdayName(entry.date)) · \(hebrewMonthOnly(entry.date))")
      Spacer(minLength: 0)
      Text(hebrewDayOnly(entry.date))
        .font(.system(size: 52, weight: .bold, design: .rounded)).minimumScaleFactor(0.5)
      Text(gregorianDayMonth(entry.date)).font(.caption).foregroundStyle(.secondary)
      Spacer(minLength: 0)
    }
    .environment(\.layoutDirection, .rightToLeft)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(weekdayName(entry.date)), \(hebrewDate(entry.date)), \(gregorianDayMonth(entry.date))")
  }
}

/// קטן: תאריך לועזי גדול, מתחת התאריך העברי.
struct CalioGregorianBigView: View {
  let entry: CalioDayEntry
  var body: some View {
    VStack(spacing: 0) {
      CalioBar(title: "\(weekdayName(entry.date)) · \(gregorianMonth(entry.date))")
      Spacer(minLength: 0)
      Text(dayNumber(entry.date))
        .font(.system(size: 52, weight: .bold, design: .rounded)).minimumScaleFactor(0.5)
      Text(hebrewDayMonth(entry.date)).font(.caption).foregroundStyle(.secondary)
      Spacer(minLength: 0)
    }
    .environment(\.layoutDirection, .rightToLeft)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(weekdayGregorian(entry.date)), \(hebrewDate(entry.date))")
  }
}

/// קטן: אירועי היום. בינוני: תאריך עברי גדול + אירועי היום.
struct CalioTodayEventsView: View {
  @Environment(\.widgetFamily) var family
  @Environment(\.colorScheme) var scheme
  let entry: CalioDayEntry
  var body: some View {
    let p = CalioPalette(scheme: scheme)
    let header = "\(gregorianShort(entry.date)) · \(hebrewDayMonth(entry.date))"
    VStack(spacing: 0) {
      CalioBar(title: family == .systemMedium ? "\(weekdayName(entry.date)) · \(header)" : header)
      HStack(alignment: .center, spacing: 10) {
        if family == .systemMedium {
          VStack(spacing: 0) {
            Text(hebrewDayOnly(entry.date))
              .font(.system(size: 44, weight: .bold, design: .rounded)).minimumScaleFactor(0.5)
            Text(hebrewMonthOnly(entry.date)).font(.caption).foregroundStyle(.secondary)
          }
          .frame(width: 92)
          .accessibilityHidden(true)
          Rectangle().fill(p.accent.opacity(0.25)).frame(width: 1).padding(.vertical, 6)
        }
        VStack(alignment: .leading, spacing: 3) {
          let max = family == .systemMedium ? 4 : 3
          if entry.events.isEmpty {
            Text("אין אירועים היום").font(.caption).foregroundStyle(.secondary)
          }
          ForEach(Array(entry.events.prefix(max).enumerated()), id: \.offset) { _, e in
            EventChipRow(e: e)
          }
          if entry.events.count > max {
            Text("ועוד \(entry.events.count - max)").font(.caption2).foregroundStyle(.secondary)
          }
          Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .padding(.horizontal, 10).padding(.top, 6).padding(.bottom, 4)
    }
    .environment(\.layoutDirection, .rightToLeft)
  }
}

struct CalioShabbatEntry: TimelineEntry {
  let date: Date
  let sh: ShabbatEntry
  let parasha: String?
}

struct CalioShabbatProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> CalioShabbatEntry {
    CalioShabbatEntry(date: Date(), sh: ShabbatEntry(date: Date(), city: "ירושלים", candle: nil, havdalah: nil), parasha: nil)
  }
  func snapshot(for c: ShabbatConfig, in context: Context) async -> CalioShabbatEntry { make(c, Date()) }
  func timeline(for c: ShabbatConfig, in context: Context) async -> Timeline<CalioShabbatEntry> {
    let now = Date()
    let e = make(c, now)
    var next = now.addingTimeInterval(1800)
    for t in [e.sh.candle, e.sh.havdalah].compactMap({ $0 }) where t > now && t < next { next = t.addingTimeInterval(30) }
    return Timeline(entries: [e], policy: .after(next))
  }
  func make(_ c: ShabbatConfig, _ now: Date) -> CalioShabbatEntry {
    let sh = ShabbatProvider().entry(c, now: now)
    return CalioShabbatEntry(date: now, sh: sh, parasha: sh.havdalah.flatMap { Parasha.on($0) })
  }
}

/// קטן: הזמן הקרוב - הדלקת נרות לפני השבת, צאת שבת בשבת עצמה.
struct CalioShabbatView: View {
  let entry: CalioShabbatEntry
  let tz = TimeZone(identifier: "Asia/Jerusalem")!
  var body: some View {
    let beforeCandle = entry.sh.candle.map { entry.date < $0 } ?? false
    let t = beforeCandle ? entry.sh.candle : entry.sh.havdalah
    let label = beforeCandle ? "הדלקת נרות" : "צאת שבת"
    VStack(spacing: 0) {
      CalioBar(title: label)
      VStack(alignment: .leading, spacing: 2) {
        Spacer(minLength: 0)
        Text(t.map { hhmm($0, tz) } ?? "-")
          .font(.system(size: 34, weight: .semibold, design: .rounded)).minimumScaleFactor(0.6)
        if let t = t, t > entry.date {
          Text(left(t)).font(.caption).foregroundStyle(.secondary)
        }
        Spacer(minLength: 0)
        Text([entry.parasha.map { "פרשת \($0)" }, entry.sh.city].compactMap { $0 }.joined(separator: " · "))
          .font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 12).padding(.bottom, 8)
    }
    .environment(\.layoutDirection, .rightToLeft)
    .accessibilityElement(children: .combine)
  }
  func left(_ t: Date) -> String {
    let m = Int(t.timeIntervalSince(entry.date) / 60)
    if m < 60 { return "עוד \(m) דקות" }
    if m < 24 * 60 { return "עוד \(m / 60):\(String(format: "%02d", m % 60)) שעות" }
    return "עוד \(m / (24 * 60)) ימים"
  }
}

struct CalioMonthEntry: TimelineEntry {
  let date: Date
  let month: SnapMonth?
  let upcoming: [SnapEvent]
}

struct CalioMonthProvider: TimelineProvider {
  func placeholder(in context: Context) -> CalioMonthEntry { CalioMonthEntry(date: Date(), month: nil, upcoming: []) }
  func getSnapshot(in context: Context, completion: @escaping (CalioMonthEntry) -> Void) { completion(load()) }
  func getTimeline(in context: Context, completion: @escaping (Timeline<CalioMonthEntry>) -> Void) {
    completion(Timeline(entries: [load()], policy: .after(nextMidnight(after: Date()))))
  }
  func load() -> CalioMonthEntry {
    let now = Date()
    let c = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: now)
    let snap = loadSnapshot()
    let m = snap?.months?.first { $0.y == c.year && $0.m == c.month }
    let up = (snap?.events ?? []).filter { $0.end > now }.sorted { $0.s < $1.s }
    return CalioMonthEntry(date: now, month: m, upcoming: Array(up.prefix(3)))
  }
}

/// גדול: לוח חודש עם נקודות צבע, והאירועים הקרובים.
struct CalioMonthView: View {
  @Environment(\.colorScheme) var scheme
  let entry: CalioMonthEntry
  var body: some View {
    let p = CalioPalette(scheme: scheme)
    let today = Calendar(identifier: .gregorian).component(.day, from: entry.date)
    VStack(spacing: 0) {
      CalioBar(title: [entry.month?.title, entry.month?.heb].compactMap { $0 }.joined(separator: " · "),
               trailing: "\(weekdayName(entry.date)) \(dayNumber(entry.date))")
      VStack(spacing: 2) {
        HStack(spacing: 0) {
          ForEach(["א׳", "ב׳", "ג׳", "ד׳", "ה׳", "ו׳", "ש׳"], id: \.self) { d in
            Text(d).font(.caption2).foregroundStyle(.secondary).frame(maxWidth: .infinity)
          }
        }
        .accessibilityHidden(true)
        if let m = entry.month {
          let weeks = stride(from: 0, to: m.days.count, by: 7).map { Array(m.days[$0..<min($0 + 7, m.days.count)]) }
          ForEach(Array(weeks.prefix(6).enumerated()), id: \.offset) { _, w in
            HStack(spacing: 0) {
              ForEach(Array(w.enumerated()), id: \.offset) { _, d in
                let isToday = d.in && d.d == today
                VStack(spacing: 1) {
                  Text("\(d.d)").font(.caption2).bold()
                    .foregroundStyle(isToday ? p.onBar : (d.in ? .primary : .secondary))
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(isToday ? p.bar : .clear))
                  Circle().fill(d.ev.first?.color ?? .clear).frame(width: 4, height: 4)
                }
                .frame(maxWidth: .infinity)
              }
            }
          }
          .accessibilityHidden(true)
        }
      }
      .padding(.horizontal, 8).padding(.top, 4)
      Rectangle().fill(p.accent.opacity(0.25)).frame(height: 1).padding(.horizontal, 10).padding(.vertical, 4)
      VStack(alignment: .leading, spacing: 3) {
        if entry.upcoming.isEmpty {
          Text("אין אירועים קרובים").font(.caption).foregroundStyle(.secondary)
        }
        ForEach(Array(entry.upcoming.enumerated()), id: \.offset) { _, e in
          EventChipRow(e: e)
        }
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 10).padding(.bottom, 6)
    }
    .environment(\.layoutDirection, .rightToLeft)
  }
}

struct CalioHebrewBigWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "CalioStyleHebrew.v1", provider: CalioDayProvider()) { entry in
      CalioHebrewBigView(entry: entry).containerBackground(for: .widget) { CalioBg() }
    }
    .configurationDisplayName("תאריך עברי")
    .description("התאריך העברי בגדול, בעיצוב של Calio")
    .supportedFamilies([.systemSmall])
    .contentMarginsDisabled()
  }
}

struct CalioGregorianBigWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "CalioStyleGregorian.v1", provider: CalioDayProvider()) { entry in
      CalioGregorianBigView(entry: entry).containerBackground(for: .widget) { CalioBg() }
    }
    .configurationDisplayName("תאריך לועזי")
    .description("התאריך הלועזי בגדול, ומתחתיו העברי")
    .supportedFamilies([.systemSmall])
    .contentMarginsDisabled()
  }
}

struct CalioTodayEventsWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "CalioStyleToday.v1", provider: CalioDayProvider()) { entry in
      CalioTodayEventsView(entry: entry).containerBackground(for: .widget) { CalioBg() }
    }
    .configurationDisplayName("אירועי היום")
    .description("האירועים של היום, בצבעי היומנים")
    .supportedFamilies([.systemSmall, .systemMedium])
    .contentMarginsDisabled()
  }
}

struct CalioShabbatStyleWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: "CalioStyleShabbat.v1", intent: ShabbatConfig.self, provider: CalioShabbatProvider()) { entry in
      CalioShabbatView(entry: entry).containerBackground(for: .widget) { CalioBg() }
    }
    .configurationDisplayName("שבת וחג")
    .description("הדלקת נרות או צאת שבת, והזמן שנשאר")
    .supportedFamilies([.systemSmall])
    .contentMarginsDisabled()
  }
}

struct CalioMonthStyleWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "CalioStyleMonth.v1", provider: CalioMonthProvider()) { entry in
      CalioMonthView(entry: entry).containerBackground(for: .widget) { CalioBg() }
    }
    .configurationDisplayName("חודש ואירועים קרובים")
    .description("לוח החודש עם נקודות צבע, והאירועים הקרובים")
    .supportedFamilies([.systemLarge])
    .contentMarginsDisabled()
  }
}

@main
struct CalioWidgets: WidgetBundle {
  var body: some Widget {
    TodayWidget()
    HebrewDateWidget()
    MonthWidget()
    // "זמני שבת" הוסר - "תאריך עברי ושבת" כבר מציג את הזמנים
    NextEventsWidget()
    CountdownWidget()
    NextEventLiveActivity()
    // בעיצוב Calio (פס סגול)
    CalioHebrewBigWidget()
    CalioGregorianBigWidget()
    CalioTodayEventsWidget()
    CalioShabbatStyleWidget()
    CalioMonthStyleWidget()
  }
}

// MARK: - האירוע הבא במסך הנעילה (Live Activity)
// אותו מבנה מוגדר גם ב-Runner/LiveActivity.swift - השמות חייבים להיות זהים.
struct CalioNextEventAttributes: ActivityAttributes {
  public struct ContentState: Codable, Hashable {
    var title: String
    var start: Date
    var end: Date
    var location: String
  }
}

struct NextEventLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: CalioNextEventAttributes.self) { ctx in
      let st = ctx.state
      HStack(alignment: .center, spacing: 12) {
        VStack(alignment: .leading, spacing: 4) {
          Text(st.title).font(.headline).lineLimit(2)
          Text("\(st.start.formatted(date: .omitted, time: .shortened))-\(st.end.formatted(date: .omitted, time: .shortened))")
            .font(.subheadline).foregroundStyle(.secondary)
          if !st.location.isEmpty {
            Text(st.location).font(.caption).foregroundStyle(.secondary).lineLimit(1)
          }
        }
        Spacer(minLength: 8)
        VStack(alignment: .trailing, spacing: 2) {
          if st.start > Date() {
            Text("בעוד").font(.caption).foregroundStyle(.secondary)
            Text(timerInterval: Date()...st.start, countsDown: true)
              .font(.title3.monospacedDigit().weight(.semibold))
              .multilineTextAlignment(.trailing)
              .frame(maxWidth: 90)
          } else {
            Text("עכשיו").font(.title3.weight(.semibold))
          }
        }
      }
      .padding(14)
      .environment(\.layoutDirection, .rightToLeft)
      .activityBackgroundTint(Color(red: 0.09, green: 0.10, blue: 0.17))
      .activitySystemActionForegroundColor(.white)
    } dynamicIsland: { ctx in
      DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          Image(systemName: "calendar")
        }
        DynamicIslandExpandedRegion(.trailing) {
          Text(ctx.state.start, style: .timer).monospacedDigit().frame(maxWidth: 70)
        }
        DynamicIslandExpandedRegion(.bottom) {
          Text(ctx.state.title).lineLimit(1)
        }
      } compactLeading: {
        Image(systemName: "calendar")
      } compactTrailing: {
        Text(ctx.state.start, style: .timer).monospacedDigit().frame(maxWidth: 48)
      } minimal: {
        Image(systemName: "calendar")
      }
    }
  }
}


// MARK: - חודש (כמו "חודש והיום" בסמסונג / "חודש" ב-Google): לוח מלא עם
// שמות האירועים, החגים וזמני השבת כמו בלוח של Calio, ותאריך עברי לכל יום.

struct MonthEntry: TimelineEntry {
  let date: Date
  let month: SnapMonth?
}

struct MonthProvider: TimelineProvider {
  func placeholder(in context: Context) -> MonthEntry { MonthEntry(date: Date(), month: nil) }
  func getSnapshot(in context: Context, completion: @escaping (MonthEntry) -> Void) { completion(load()) }
  func getTimeline(in context: Context, completion: @escaping (Timeline<MonthEntry>) -> Void) {
    // מתעדכן בחצות (היום המסומן) ובכל פעם שהאפליקציה כותבת נתונים חדשים
    let next = Calendar.current.startOfDay(for: Date()).addingTimeInterval(86400 + 60)
    completion(Timeline(entries: [load()], policy: .after(next)))
  }
  func load() -> MonthEntry {
    let now = Date()
    let c = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: now)
    let m = loadSnapshot()?.months?.first { $0.y == c.year && $0.m == c.month }
    return MonthEntry(date: now, month: m)
  }
}

struct MonthWidgetView: View {
  let entry: MonthEntry
  var body: some View {
    let cal = Calendar(identifier: .gregorian)
    let today = cal.component(.day, from: entry.date)
    let fmt: DateFormatter = {
      let f = DateFormatter(); f.locale = Locale(identifier: "he"); f.dateFormat = "LLLL yyyy"; return f
    }()
    VStack(spacing: 3) {
      HStack {
        Text(entry.month?.title ?? fmt.string(from: entry.date)).font(.headline)
        Spacer()
        if let h = entry.month?.heb { Text(h).font(.caption).foregroundStyle(.secondary) }
      }
      .accessibilityElement(children: .combine)
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 0) {
        ForEach(["א׳", "ב׳", "ג׳", "ד׳", "ה׳", "ו׳", "ש׳"], id: \.self) {
          Text($0).font(.system(size: 10)).foregroundStyle(.secondary)
        }
      }
      .accessibilityHidden(true)
      if let m = entry.month {
        // 5 או 6 שבועות - בלי שורה ריקה בסוף
        let weeks = m.days.count / 7
        let used = (0..<weeks).filter { w in m.days[(w * 7)..<(w * 7 + 7)].contains { $0.in } }
        VStack(spacing: 2) {
          ForEach(used, id: \.self) { w in
            HStack(spacing: 2) {
              ForEach(0..<7, id: \.self) { i in
                dayCell(m.days[w * 7 + i], today: today)
              }
            }
            .frame(maxHeight: .infinity)
          }
        }
      } else {
        Spacer()
        Text("פתח את Calio כדי להציג את החודש").font(.caption).foregroundStyle(.secondary)
        Spacer()
      }
    }
    .environment(\.layoutDirection, .rightToLeft)
  }

  @ViewBuilder
  func dayCell(_ d: SnapDay, today: Int) -> some View {
    let isToday = d.in && d.d == today
    VStack(alignment: .leading, spacing: 1) {
      HStack(spacing: 2) {
        Text("\(d.d)")
          .font(.system(size: 11, weight: isToday ? .bold : .semibold))
          .foregroundStyle(isToday ? chipText : (d.in ? Color.primary : Color.secondary))
          .padding(.horizontal, isToday ? 3 : 0)
          .background(Capsule().fill(isToday ? periwinkle : .clear))
        Text(d.h).font(.system(size: 8)).foregroundStyle(.secondary).lineLimit(1)
      }
      if d.in {
        ForEach(Array(d.ev.prefix(2).enumerated()), id: \.offset) { _, c in
          Text(widgetSticker(c.t).1)
            .font(.system(size: 8.5, weight: .semibold))
            .lineLimit(1)
            .foregroundStyle(chipText)
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 3).fill(c.color ?? periwinkle))
        }
        if d.n > 2 {
          Text("+\(d.n - 2)").font(.system(size: 8)).foregroundStyle(.secondary)
        }
      }
      Spacer(minLength: 0)
    }
    .padding(2)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .overlay(RoundedRectangle(cornerRadius: 6).stroke(isToday ? periwinkle : .clear, lineWidth: 1.5))
    .opacity(d.in ? 1 : 0.35)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(d.in
      ? "\(isToday ? "היום, " : "")\(d.d), \(d.h)" + (d.n == 0 ? "" : ", " + d.ev.map { widgetSticker($0.t).1 }.joined(separator: ", "))
      : "")
    .accessibilityHidden(!d.in)
  }
}

struct MonthWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "CalioMonth.v1", provider: MonthProvider()) { entry in
      MonthWidgetView(entry: entry)
        .containerBackground(for: .widget) { WidgetBg() }
    }
    .configurationDisplayName("חודש")
    .description("החודש כמו בלוח של Calio: אירועים, חגים ושבת, ותאריך עברי.")
    .supportedFamilies([.systemLarge])
  }
}
