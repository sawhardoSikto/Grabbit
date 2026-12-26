import Foundation
import GrabbitEngine

public enum LinkKind {
  public static func video(_ url: URL) -> Bool {
    let host = (url.host ?? "").lowercased()
    let path = url.path.lowercased()
    if ["mpd", "m3u8"].contains(url.pathExtension.lowercased()) { return true }
    if ["mp4", "mov", "mkv", "webm", "mp3", "zip", "pdf"].contains(url.pathExtension.lowercased()) {
      return false
    }
    func isSite(_ root: String) -> Bool { host == root || host.hasSuffix("." + root) }
    if isSite("facebook.com") {
      return ["/reel/", "/reels/", "/share/", "/watch", "/videos/", "/video.php", "/posts/"]
        .contains(where: { path.contains($0) })
    }
    return [
      "fb.watch", "fb.com", "youtube.com", "youtu.be", "youtube-nocookie.com", "instagram.com",
      "tiktok.com", "vimeo.com", "dailymotion.com", "twitch.tv", "x.com", "twitter.com",
    ].contains(where: isSite)
  }
}

public struct VideoChoice: Identifiable, Codable, Sendable, Equatable {
  public let mediaID: String
  public let video: String?
  public let audio: String?
  public let audioOnly: Bool
  public let ext: String
  public let label: String
  public let dimensions: String
  public let codec: String
  public let estimated: Int64?
  public let height: Int
  public var id: String { "\(audioOnly ? "a":"v")/\(video ?? "")/\(audio ?? "")/\(ext)" }
  public var preference: String { "\(audioOnly ? "audio":label)|\(ext)" }
  public var ids: [String] { [video, audio].compactMap { $0 } }
}
public struct PlaylistEntry: Identifiable, Sendable {
  public let id: Int
  public let title: String
  public let link: URL
}
public struct Catalog: Sendable {
  public let title: String
  public let thumbnail: URL?
  public let duration: Int?
  public let choices: [VideoChoice]
  public let entries: [PlaylistEntry]
  public var suggestedName: String {
    let invalid = CharacterSet.controlCharacters.union(.illegalCharacters).union(
      CharacterSet(charactersIn: "/\\:")
    )
    .union(CharacterSet(charactersIn: "\u{202a}"..."\u{202e}")).union(
      CharacterSet(charactersIn: "\u{2066}"..."\u{2069}"))
    var value = String(title.prefix(150)).components(separatedBy: invalid).joined(separator: "_")
      .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
    while value.utf8.count > 170 { value.removeLast() }
    return value.isEmpty ? "Video" : value
  }
}
private typealias Object = [String: Any]
private func link(_ raw: Any?) -> URL? {
  guard let text = raw as? String, let source = try? Source(text) else { return nil }
  return source.url
}
private func value(_ item: Any?) -> Int? {
  guard let n = (item as? NSNumber)?.doubleValue, n.isFinite, n > 0, n < 1e14 else { return nil }
  return Int(n)
}
private struct Track {
  let id: String
  let ext: String
  let v: String?
  let a: String?
  let width: Int
  let height: Int
  let size: Int64?
  let quality: Double
  var onlyAudio: Bool { v == "none" && a != "none" }
  var isAAC: Bool { a?.hasPrefix("mp4a") == true || a == "aac" || ext == "m4a" }
  init?(_ f: Object, duration: Int?) {
    guard let id = f["format_id"] as? String, !id.isEmpty, id.utf8.count <= 160,
      id.utf8.allSatisfy({
        (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0)
          || [45, 46, 95].contains($0)
      }),
      let ext = f["ext"] as? String,
      ["mp4", "webm", "m4a", "mov", "mp3", "flv", "ogg", "aac", "opus", "mkv", "ts"].contains(ext),
      let proto = f["protocol"] as? String,
      ["https", "http", "http_dash_segments", "m3u8_native", "m3u8"].contains(proto),
      link(f["url"]) != nil, (f["has_drm"] as? Bool) != true
    else { return nil }
    self.id = id
    self.ext = ext
    v = f["vcodec"] as? String
    a = f["acodec"] as? String
    guard v != "none" || a != "none" else { return nil }
    width = value(f["width"]) ?? 0
    height = value(f["height"]) ?? 0
    let bitrate = (f["tbr"] as? NSNumber)?.doubleValue ?? 0
    quality = bitrate.isFinite ? bitrate : 0
    if let bytes = value(f["filesize"]) ?? value(f["filesize_approx"]) {
      size = Int64(bytes)
    } else if let duration, quality > 0, quality * Double(duration) < 1e13 {
      size = Int64(quality * 125 * Double(duration))
    } else {
      size = nil
    }
  }
}
extension Catalog {
  static func parse(_ data: Data) throws -> Catalog {
    guard let raw = try? JSONSerialization.jsonObject(with: data) as? Object else {
      throw DownloadError("No readable video metadata. Check the public video link.")
    }
    if raw["is_live"] as? Bool == true
      || ["is_live", "is_upcoming"].contains(raw["live_status"] as? String ?? "")
    {
      throw DownloadError("Live and upcoming streams are not supported. Use a finished video.")
    }
    if raw["_has_drm"] as? Bool == true || raw["has_drm"] as? Bool == true {
      throw DownloadError("This video is DRM protected.")
    }
    let title = String((raw["title"] as? String ?? "Video").prefix(512))
    let thumb = link(raw["thumbnail"])
    let duration = value(raw["duration"])
    if let entries = raw["entries"] as? [Any] {
      let options: [PlaylistEntry] = entries.prefix(100).enumerated().compactMap { i, e in
        guard let entry = e as? Object, let url = link(entry["webpage_url"]) ?? link(entry["url"]),
          entry["is_live"] as? Bool != true
        else { return nil }
        return PlaylistEntry(
          id: i, title: String((entry["title"] as? String ?? "Video \(i+1)").prefix(256)), link: url
        )
      }
      guard !options.isEmpty else {
        throw DownloadError("No public items in this playlist. Try an individual video link.")
      }
      return Catalog(title: title, thumbnail: thumb, duration: nil, choices: [], entries: options)
    }
    guard let mediaID = raw["id"] as? String, !mediaID.isEmpty, mediaID.utf8.count <= 512 else {
      throw DownloadError("This link does not identify a single video.")
    }
    let tracks = ((raw["formats"] as? [Object]) ?? [raw]).compactMap {
      Track($0, duration: duration)
    }
    let audio = tracks.filter(\.onlyAudio).sorted { $0.quality > $1.quality }
    let videos = tracks.filter { !$0.onlyAudio }.sorted { l, r in
      if l.height != r.height { return l.height > r.height }
      if (l.ext == "mp4") != (r.ext == "mp4") { return l.ext == "mp4" }
      if (l.v?.hasPrefix("avc") == true) != (r.v?.hasPrefix("avc") == true) {
        return l.v?.hasPrefix("avc") == true
      }
      return l.quality > r.quality
    }
    var result: [VideoChoice] = []
    var seen = Set<String>()
    for v in videos {
      let separate = v.a == "none"
      let companion: Track? =
        separate
        ? (audio.first(where: { v.ext == "mp4" ? $0.isAAC : $0.ext == "webm" }) ?? audio.first)
        : nil
      if separate && companion == nil && videos.contains(where: { $0.a != "none" }) { continue }
      let ext =
        (v.ext == "mp4" || v.ext == "mov") && (companion?.isAAC ?? true)
        ? "mp4" : (v.ext == "webm" && (companion?.ext ?? "webm") == "webm" ? "webm" : "mkv")
      let dims = v.width > 0 && v.height > 0 ? "\(v.width)×\(v.height)" : ""
      let shortSide = v.width > 0 && v.height > 0 ? min(v.width, v.height) : v.height
      let quality =
        shortSide > 0
        ? "\(shortSide)p"
        : (["hd", "sd"].contains(v.id.lowercased()) ? v.id.uppercased() : "Original")
      let label = quality + (separate && companion == nil ? " • silent" : "")
      if !seen.insert(label + "-" + ext + "-" + dims).inserted { continue }
      var estimate = v.size
      if let companion { estimate = v.size.flatMap { n in companion.size.map { n + $0 } } }
      result.append(
        VideoChoice(
          mediaID: mediaID, video: v.id, audio: companion?.id, audioOnly: false, ext: ext,
          label: label, dimensions: dims,
          codec: v.v?.components(separatedBy: ".").first ?? "", estimated: estimate,
          height: v.height))
    }
    if let a = audio.first(where: { $0.isAAC }) ?? audio.first
      ?? videos.last(where: { $0.a != "none" })
    {
      let ext = a.isAAC || (a.ext == "mp4" && a.a == nil) ? "m4a" : (a.a == "opus" ? "opus" : "mka")
      result.append(
        VideoChoice(
          mediaID: mediaID, video: nil, audio: a.id, audioOnly: true, ext: ext, label: "Audio only",
          dimensions: "",
          codec: a.a?.components(separatedBy: ".").first ?? "",
          estimated: a.onlyAudio ? a.size : nil, height: 0))
    }
    guard !result.isEmpty else {
      throw DownloadError("No supported, unprotected video or audio streams were found.")
    }
    return Catalog(title: title, thumbnail: thumb, duration: duration, choices: result, entries: [])
  }
}
