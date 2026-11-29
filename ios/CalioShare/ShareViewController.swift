import UIKit
import UniformTypeIdentifiers

/// "שיתוף ל-Calio": טקסט / קישור / תמונה מוואטסאפ, מייל, תמונות וכו׳.
/// הטקסט עובר לאפליקציה בקישור calio://share; תמונה עוברת דרך הלוח (UIPasteboard).
final class ShareViewController: UIViewController {
  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    Task { await handle() }
  }

  private func handle() async {
    let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
    var texts: [String] = []
    var image: UIImage?
    for item in items {
      if let t = item.attributedContentText?.string, !t.isEmpty { texts.append(t) }
      for p in item.attachments ?? [] {
        if p.hasItemConformingToTypeIdentifier(UTType.image.identifier), image == nil {
          if let obj = try? await p.loadItem(forTypeIdentifier: UTType.image.identifier) {
            if let url = obj as? URL, let d = try? Data(contentsOf: url) { image = UIImage(data: d) }
            else if let d = obj as? Data { image = UIImage(data: d) }
            else if let i = obj as? UIImage { image = i }
          }
        } else if p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
          if let s = try? await p.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String {
            texts.append(s)
          }
        } else if p.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
          if let u = try? await p.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL {
            texts.append(u.absoluteString)
          }
        }
      }
    }
    var comps = URLComponents()
    comps.scheme = "calio"
    comps.host = "share"
    if let img = image {
      UIPasteboard.general.image = img
      comps.queryItems = [URLQueryItem(name: "image", value: "1")]
    } else {
      // בלי כפילויות (וואטסאפ שולח לפעמים גם טקסט וגם קובץ טקסט)
      var seen = Set<String>()
      let joined = texts.filter { seen.insert($0).inserted }.joined(separator: "\n")
      comps.queryItems = [URLQueryItem(name: "text", value: String(joined.prefix(6000)))]
    }
    if let url = comps.url { openContainingApp(url) }
    extensionContext?.completeRequest(returningItems: nil)
  }

  /// הרחבת שיתוף לא יכולה לקרוא ל-UIApplication.shared - מחפשים בשרשרת ה-responders
  /// אובייקט שמממש openURL:options:completionHandler: וקוראים לו דינמית.
  private func openContainingApp(_ url: URL) {
    let sel = NSSelectorFromString("openURL:options:completionHandler:")
    var r: UIResponder? = self
    while let cur = r {
      if cur.responds(to: sel) {
        typealias Open = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, AnyObject?) -> Void
        let imp = cur.method(for: sel)
        let f = unsafeBitCast(imp, to: Open.self)
        f(cur, sel, url as NSURL, NSDictionary(), nil)
        return
      }
      r = cur.next
    }
  }
}
