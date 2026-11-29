import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  // פתיחת קובץ יומן (‎.ics) מהמייל / מהקבצים: "פתח ב-Calio"
  override func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
                      options connectionOptions: UIScene.ConnectionOptions) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    for c in connectionOptions.urlContexts { CalioOpenFile.handle(c.url) }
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
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    channel = ch
  }

  static func handle(_ url: URL) {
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
