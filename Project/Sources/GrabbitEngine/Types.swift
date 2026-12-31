import Foundation
import GrabbitSystem

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

public struct DownloadError: Error, CustomStringConvertible, Sendable {
  public let description: String
  public init(_ message: String) { description = message }
}
public struct Source: Codable, Sendable {
  public let url: URL
  public var authorization: String?
  public var cookie: String?
  public var referer: String?
  public var userAgent = "Grabbit/0.1"
  public init(_ text: String) throws {
    guard let u = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
      Self.valid(u)
    else {
      throw DownloadError("Use an HTTP or HTTPS link without embedded credentials.")
    }
    url = u
  }
  static func valid(_ u: URL) -> Bool {
    ["http", "https"].contains(u.scheme?.lowercased() ?? "") && !(u.host ?? "").isEmpty
      && u.user == nil && u.password == nil
  }
  func request(range: String?, validator: String?) throws -> URLRequest {
    var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 45)
    r.httpShouldHandleCookies = false
    for (key, value) in [
      ("User-Agent", Optional(userAgent)), ("Authorization", authorization),
      ("Cookie", cookie), ("Referer", referer), ("Accept-Encoding", "identity"),
      ("Range", range), ("If-Range", validator),
    ] {
      if let value {
        guard value.utf8.count <= 16384,
          !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        else { throw DownloadError("Invalid HTTP header.") }
        r.setValue(value, forHTTPHeaderField: key)
      }
    }
    return r
  }
}
public struct Metadata: Sendable {
  public let name: String
  public let length: Int64?
  public let type: String
  public let resumable: Bool
  let identity: String
  let validator: String?
}
public struct Options: Sendable {
  public var connections = 8
  public var bytesPerSecond: Int64 = 0
  public var checksum: String?
  public var restart = false
  public var refresh = false
  public var keepAwake = true
  public var retries = 4
  public init() {}
}
public enum Phase: String, Sendable {
  case connecting, downloading, paused, merging, verifying, complete
}
public struct ProgressEvent: Sendable {
  public let detail: String?
  public init(
    phase: Phase, bytes: Int64, total: Int64?, bytesPerSecond: Double, detail: String? = nil
  ) {
    self.detail = detail
    self.phase = phase
    self.bytes = bytes
    self.total = total
    self.bytesPerSecond = bytesPerSecond
  }
  public let phase: Phase
  public let bytes: Int64
  public let total: Int64?
  public let bytesPerSecond: Double
}
public typealias ProgressSink = @Sendable (ProgressEvent) -> Void

func hex(_ bytes: [UInt8]) -> String { bytes.map { String(format: "%02x", $0) }.joined() }
func fingerprint(_ string: String) -> String {
  var bytes = [UInt8](repeating: 0, count: 32)
  let data = Data(string.utf8)
  precondition(data.withUnsafeBytes { gb_id($0.baseAddress, data.count, &bytes) } == 1)
  return hex(bytes)
}
func safeName(_ proposed: String) -> String {
  let invalid = CharacterSet.controlCharacters.union(CharacterSet(charactersIn: "/\\:"))
    .union(CharacterSet(charactersIn: "\u{202a}"..."\u{202e}"))
    .union(CharacterSet(charactersIn: "\u{2066}"..."\u{2069}"))
  var s = proposed.components(separatedBy: invalid).joined(separator: "_")
    .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
  while s.utf8.count > 200 { s.removeLast() }
  return s.isEmpty ? "download.bin" : s
}
func httpDate(_ value: String?) -> Date? {
  guard let value else { return nil }
  let format = DateFormatter()
  format.locale = Locale(identifier: "en_US_POSIX")
  format.timeZone = TimeZone(secondsFromGMT: 0)
  format.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
  return format.date(from: value)
}
extension HTTPURLResponse {
  func header(_ key: String) -> String? { value(forHTTPHeaderField: key) }
  var strongValidator: String? {
    if let tag = header("ETag") {
      guard tag.count >= 2, tag.first == "\"", tag.last == "\"",
        !tag.dropFirst().dropLast().contains("\"")
      else { return nil }
      return tag
    }
    if let date = httpDate(header("Date")), let modified = httpDate(header("Last-Modified")),
      date.timeIntervalSince(modified) >= 60
    {
      return header("Last-Modified")
    }
    return nil
  }
  var resourceID: String { fingerprint(url?.absoluteString ?? "") }
  func validateContent() throws {
    if let encoding = header("Content-Encoding"), encoding.lowercased() != "identity" {
      throw DownloadError("Server ignored identity encoding. Cannot safely verify byte positions.")
    }
    let type = mimeType?.lowercased() ?? ""
    let attachment = header("Content-Disposition")?.lowercased().hasPrefix("attachment") == true
    if !attachment && ["text/html", "application/xhtml+xml"].contains(type) {
      throw DownloadError(
        "This link opens a web or login page. Copy the actual file link or use an authorized session."
      )
    }
    if [
      "application/vnd.apple.mpegurl", "application/x-mpegurl", "application/dash+xml",
      "audio/mpegurl",
    ].contains(type)
      || ["m3u8", "mpd"].contains(url?.pathExtension.lowercased() ?? "")
    {
      throw DownloadError(
        "Streaming playlist detected. This needs the video module in milestone 4.")
    }
  }
  func metadata() throws -> Metadata {
    guard [200, 206, 416].contains(statusCode) else { throw statusFailure(statusCode) }
    var length: Int64?
    var ranges = false
    if statusCode == 416 {
      guard header("Content-Range") == "bytes */0" else {
        throw DownloadError("Range rejected by server.")
      }
      length = 0
    } else {
      try validateContent()
      if statusCode == 206 {
        let field = header("Content-Range") ?? ""
        guard field.hasPrefix("bytes 0-0/") else { throw DownloadError("Invalid probe range.") }
        if let n = Int64(field.dropFirst(10)), n > 0 {
          length = n
          ranges = strongValidator != nil
        } else if field != "bytes 0-0/*" {
          throw DownloadError("Invalid file length.")
        }
      } else if expectedContentLength >= 0 {
        length = expectedContentLength
      }
    }
    var name = suggestedFilename ?? url?.lastPathComponent ?? "download.bin"
    if name == "Unknown" || name.isEmpty, let leaf = url?.lastPathComponent, !leaf.isEmpty {
      name = leaf
    }
    let cd = header("Content-Disposition") ?? ""
    if let r = cd.range(of: "filename*=UTF-8''", options: .caseInsensitive),
      let encoded = cd[r.upperBound...].split(separator: ";").first,
      let decoded = String(encoded).removingPercentEncoding
    {
      name = decoded
    }
    return Metadata(
      name: safeName(name), length: length, type: mimeType ?? "unknown",
      resumable: ranges, identity: resourceID, validator: strongValidator)
  }
}
func statusFailure(_ status: Int) -> DownloadError {
  switch status {
  case 401, 403, 410:
    return DownloadError(
      "HTTP \(status). Authorization required or link expired. Supply an authorized fresh link.")
  case 404: return DownloadError("HTTP 404. File not found.")
  default: return DownloadError("Unexpected HTTP \(status).")
  }
}
