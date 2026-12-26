import AppKit
import SafariServices

final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
  func beginRequest(with context: NSExtensionContext) {
    let request = context.inputItems.first as? NSExtensionItem
    let dict = request?.userInfo?[SFExtensionMessageKey] as? [String: Any]
    var sent = false
    if let raw = dict?["url"] as? String, raw.utf8.count <= 16384, let u = URL(string: raw),
      u.user == nil, u.password == nil, ["http", "https", "magnet"].contains(u.scheme ?? "")
    {
      var c = URLComponents()
      c.scheme = "grabbit"
      c.host = "review"
      c.queryItems = [URLQueryItem(name: "url", value: raw)]
      if let url = c.url { sent = NSWorkspace.shared.open(url) }
    }
    let reply = NSExtensionItem()
    reply.userInfo = [SFExtensionMessageKey: ["ok": sent]]
    context.completeRequest(returningItems: [reply], completionHandler: nil)
  }
}
