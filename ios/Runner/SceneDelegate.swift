import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  // פתיחת קובץ יומן (‎.ics) מהמייל / מהקבצים: "פתח ב-Calio"
  override func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
                      options connectionOptions: UIScene.ConnectionOptions) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    for c in connectionOptions.urlContexts { CalioOpenFile.handle(c.url) }
    if let item = connectionOptions.shortcutItem { CalioOpenFile.handleAction(item.type) }
  }

  // לחיצה ארוכה על סמל האפליקציה: אירוע חדש / משימה חדשה / היום / חיפוש
  override func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                            completionHandler: @escaping (Bool) -> Void) {
    CalioOpenFile.handleAction(shortcutItem.type)
    completionHandler(true)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    super.scene(scene, openURLContexts: URLContexts)
    for c in URLContexts { CalioOpenFile.handle(c.url) }
  }
}

/// ערוץ calio/open_file: מעביר את תוכן קובץ היומן ל-Dart (גם בהפעלה קרה).
enum CalioOpenFile {
  static var channel: FlutterMethodChannel?
  static var pending: String?

  static func register(_ registrar: FlutterPluginRegistrar) {
    let ch = FlutterMethodChannel(name: "calio/open_file", binaryMessenger: registrar.messenger())
    ch.setMethodCallHandler { call, result in
      if call.method == "pending" {
        result(pending)
        pending = nil
      } else if call.method == "pendingAction" {
        result(pendingAction)
        pendingAction = nil
      } else if call.method == "pendingShare" {
        result(pendingShare)
        pendingShare = nil
      } else if call.method == "clipboardEvent" {
        // האם בלוח ההעתקה יש טקסט שנראה כמו אירוע. הזיהוי לא קורא את התוכן
        // (בלי בקשת "הדבקה"); מחזיר את מספר השינוי של הלוח, כדי לא להציע פעמיים
        let pb = UIPasteboard.general
        guard pb.hasStrings else { result(nil); return }
        if #available(iOS 15.0, *) {
          let pattern = UIPasteboard.DetectionPattern.calendarEvent
          let patterns: Set<UIPasteboard.DetectionPattern> = [pattern]
          pb.detectPatterns(for: patterns) { (r: Result<Set<UIPasteboard.DetectionPattern>, Error>) in
            let found = (try? r.get())?.contains(pattern) ?? false
            DispatchQueue.main.async { result(found ? pb.changeCount : nil) }
          }
        } else {
          result(nil)
        }
      } else if call.method == "clipboardText" {
        // קריאת הטקסט - רק אחרי "יצירת אירוע" (iOS מבקש אישור הדבקה)
        result(UIPasteboard.general.string)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    channel = ch
  }

  /// שיתוף ל-Calio: calio://share?text=... או ?image=1 (התמונה בלוח)
  static func handleShare(_ url: URL) {
    let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
    var payload: [String: Any] = [:]
    if q.contains(where: { $0.name == "image" }),
       let img = UIPasteboard.general.image,
       let data = img.jpegData(compressionQuality: 0.85) {
      payload["image"] = FlutterStandardTypedData(bytes: data)
    } else if let t = q.first(where: { $0.name == "text" })?.value, !t.isEmpty {
      payload["text"] = t
    } else { return }
    if let ch = channel { ch.invokeMethod("shared", arguments: payload) }
    pendingShare = payload
  }

  static var pendingShare: [String: Any]?
  static var pendingAction: String?

  /// פעולה מהירה (סמל / Siri). אם Flutter עוד לא מוכן - נשמרת עד שיבקש.
  static func handleAction(_ action: String) {
    // גם נשמרת: בהפעלה קרה Dart עוד לא מאזין לערוץ
    pendingAction = action
    channel?.invokeMethod("action", arguments: action)
  }

  static func handle(_ url: URL) {
    if url.scheme == "calio" { handleShare(url); return }
    guard url.isFileURL else { return }
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
    guard let text = try? String(contentsOf: url, encoding: .utf8) else { return }
    if let ch = channel {
      ch.invokeMethod("openIcs", arguments: text)
    }
    pending = text
  }
}
