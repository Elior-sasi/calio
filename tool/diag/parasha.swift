import Foundation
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

  static var cache: [Int: [Int: String]] = [:]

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

let t0 = Date()
var d = Date()
for _ in 0..<60 {
  let st = Date()
  let p = Parasha.on(d)
  if p != nil || Parasha.isShabbat(Parasha.dayNo(d)) { print(d, p ?? "-", String(format: "%.3fs", Date().timeIntervalSince(st))) }
  d = d.addingTimeInterval(86400)
}
print("total", Date().timeIntervalSince(t0))
let f = DateFormatter(); f.calendar = Calendar(identifier: .hebrew)
f.locale = Locale(identifier: "he_IL@calendar=hebrew;numbers=hebr"); f.dateStyle = .long
print(f.string(from: Date()))
