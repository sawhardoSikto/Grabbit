import Foundation

#if os(macOS) && !HOST_TEST
  import AppKit
#endif

struct Envelope: Decodable { let url: String }
func reviewURL(_ raw: String) -> URL? {
  guard raw.utf8.count <= 16384,
    !raw.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
    let url = URL(string: raw), url.user == nil, url.password == nil,
    (["http", "https"].contains(url.scheme?.lowercased() ?? "") && !(url.host ?? "").isEmpty)
      || raw.hasPrefix("magnet:?xt=")
  else { return nil }
  var c = URLComponents()
  c.scheme = "grabbit"
  c.host = "review"
  c.queryItems = [URLQueryItem(name: "url", value: raw)]
  return c.url
}
func readBytes(_ n: Int) -> Data? {
  var data = Data()
  while data.count < n {
    guard let next = try? FileHandle.standardInput.read(upToCount: n - data.count), !next.isEmpty
    else { return nil }
    data.append(next)
  }
  return data
}
@main struct NativeHost {
  @MainActor static func main() {
    guard let head = readBytes(4) else { return }
    let length = Int(head.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) })
    var ok = false
    if length > 0, length <= 65536, let body = readBytes(length),
      let msg = try? JSONDecoder().decode(Envelope.self, from: body), let url = reviewURL(msg.url)
    {
      #if os(macOS) && !HOST_TEST
        ok = NSWorkspace.shared.open(url)
      #else
        ok = url.host == "review"
      #endif
    }
    let result = Data((ok ? "{\"ok\":true}" : "{\"ok\":false}").utf8)
    var count = UInt32(result.count)
    withUnsafeBytes(of: &count) { FileHandle.standardOutput.write(Data($0)) }
    FileHandle.standardOutput.write(result)
  }
}
