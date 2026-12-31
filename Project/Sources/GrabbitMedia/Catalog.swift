import Foundation
import GrabbitEngine

public enum LinkKind {
  public static func video(_ url: URL) -> Bool {
    let host = (url.host ?? "").lowercased()
    let path = url.path.lowercased()
    if ["mpd", "m3u8", "mov", "mkv", "webm", "m4v", "ts"].contains(url.pathExtension.lowercased()) {
      return true
    }
    if ["mp4", "mp3", "zip", "pdf"].contains(url.pathExtension.lowercased()) {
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
  // These optional fields keep old history records readable.
  public let trackSizes: [Int64?]?
  public let expectedTracks: [Int64?]?
  public let requiresAudio: Bool?
  public let language: String?
  public let audioRole: String?
  public var languageLabel: String {
    let name = language.flatMap { Locale.current.localizedString(forIdentifier: $0) ?? $0 }
    let parts = [name, audioRole].compactMap { $0 }
    return parts.isEmpty ? "Source audio" : parts.joined(separator: " · ")
  }
  public var audioKey: String { (language ?? "") + "|" + (audioRole ?? "") }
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
  let direct: Bool
  let language: String?
  let role: String?
  let priority: Int
  let preference: Int
  var soundKey: String { (language ?? "") + "|" + (role ?? "") }
  func preferred(to other: Track) -> Bool {
    if priority != other.priority { return priority > other.priority }
    if preference != other.preference { return preference > other.preference }
    if quality != other.quality { return quality > other.quality }
    return id < other.id
  }
  var onlyAudio: Bool { v == "none" && a != "none" }
  var isAAC: Bool { a?.hasPrefix("mp4a") == true || a == "aac" || (a == nil && ext == "m4a") }
  init?(_ f: Object, original: String?) {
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
    let tag = (f["language"] as? String)?.lowercased().replacingOccurrences(of: "_", with: "-")
    language = tag.flatMap { $0.isEmpty || $0 == "und" || $0.count > 32 ? nil : $0 }
    let note = ["format_note", "format", "audio_track"].compactMap { f[$0] as? String }.joined(
      separator: " "
    ).lowercased()
    preference = (f["language_preference"] as? NSNumber)?.intValue ?? -1
    if note.contains("descriptive") || note.contains("audio description")
      || tag?.hasSuffix("-desc") == true
    {
      role = "Audio description"
      priority = -2
    } else if note.contains("dubbed") || note.contains("auto-dub") || note.contains("dub audio") {
      role = "Dubbed"
      priority = -1
    } else if note.contains("original") || f["is_original"] as? Bool == true
      || (original != nil && language == original)
    {
      role = "Original"
      priority = 3
    } else if note.contains("default") {
      role = "Default"
      priority = 1
    } else {
      role = nil
      priority = 0
    }
    self.id = id
    self.ext = ext
    direct = proto == "https" || proto == "http"
    v = f["vcodec"] as? String
    a = f["acodec"] as? String
    guard v != "none" || a != "none" else { return nil }
    width = value(f["width"]) ?? 0
    height = value(f["height"]) ?? 0
    let bitrate = (f["tbr"] as? NSNumber)?.doubleValue ?? 0
    quality = bitrate.isFinite ? bitrate : 0
    // Only declared stream sizes have a defensible byte count. HLS tbr is often peak bandwidth.
    size = value(f["filesize"]).map { Int64($0) }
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
    let original = (raw["original_language"] as? String)?.lowercased().replacingOccurrences(
      of: "_", with: "-")
    let tracks = ((raw["formats"] as? [Object]) ?? [raw]).compactMap {
      Track($0, original: original)
    }
    var audioKeys = Set<String>()
    let audio = tracks.filter { $0.onlyAudio && $0.isAAC }
      .sorted { $0.preferred(to: $1) }.filter { audioKeys.insert($0.soundKey).inserted }
    let soundSources = tracks.filter { $0.a != "none" }
    let hasOriginal = soundSources.contains { $0.priority == 3 }
    let videos = tracks.filter { t in
      guard !t.onlyAudio, ["mp4", "mov", "ts", "mkv", "webm"].contains(t.ext) else { return false }
      let codec = t.v?.lowercased() ?? ""
      let known = [
        "avc", "h264", "hevc", "hvc", "hev", "h265", "av01", "av1", "vp9", "vp09", "mp4v",
      ].contains { codec.hasPrefix($0) }
      guard known || (codec.isEmpty && ["mp4", "mov", "ts"].contains(t.ext)) else { return false }
      if t.a == "none" {
        return !audio.isEmpty
          || !tracks.contains { $0.onlyAudio || ($0.v != "none" && $0.a != "none") }
      }
      return t.isAAC || (t.a == nil && ["mp4", "mov", "ts"].contains(t.ext))
    }.sorted { l, r in
      if l.height != r.height { return l.height > r.height }
      if (l.ext == "mp4") != (r.ext == "mp4") { return l.ext == "mp4" }
      if (l.v?.hasPrefix("avc") == true) != (r.v?.hasPrefix("avc") == true) {
        return l.v?.hasPrefix("avc") == true
      }
      if (l.size != nil) != (r.size != nil) { return l.size != nil }
      return l.quality > r.quality
    }
    var ranked: [(VideoChoice, Track)] = []
    var seen = Set<String>()
    for v in videos {
      let separate = v.a == "none"
      let companions: [Track?] = separate && !audio.isEmpty ? audio.map { Optional($0) } : [nil]
      for companion in companions {
        let sound = companion ?? v
        let ext = "mp4"
        let dims = v.width > 0 && v.height > 0 ? "\(v.width)×\(v.height)" : ""
        let shortSide = v.width > 0 && v.height > 0 ? min(v.width, v.height) : v.height
        let quality =
          shortSide > 0
          ? "\(shortSide)p"
          : (["hd", "sd"].contains(v.id.lowercased()) ? v.id.uppercased() : "Original")
        let label = quality + (separate && companion == nil ? " • silent" : "")
        let key = [label, ext, dims, sound.soundKey].joined(separator: "/")
        if !seen.insert(key).inserted { continue }
        var estimate = v.size
        if let companion { estimate = v.size.flatMap { n in companion.size.map { n + $0 } } }
        ranked.append(
          (
            VideoChoice(
              mediaID: mediaID, video: v.id, audio: companion?.id, audioOnly: false, ext: ext,
              label: label, dimensions: dims,
              codec: v.v?.components(separatedBy: ".").first ?? "", estimated: estimate,
              height: v.height,
              trackSizes: ([v] + [companion].compactMap { $0 }).map { $0.size },
              expectedTracks: ([v] + [companion].compactMap { $0 }).map {
                $0.direct ? $0.size : nil
              },
              requiresAudio: companion != nil || (v.a != nil && v.a != "none"),
              language: sound.language, audioRole: sound.role), sound
          ))
      }
    }
    // Keep all available resolutions together for each language. Never let bitrate pick a dub.
    let groups = Dictionary(grouping: ranked, by: { $0.0.audioKey })
    let ordered = groups.keys.sorted { lhs, rhs in
      guard let a = groups[lhs]?.first?.1, let b = groups[rhs]?.first?.1 else { return lhs < rhs }
      if a.priority != b.priority { return a.priority > b.priority }
      if a.preference != b.preference { return a.preference > b.preference }
      if (a.language == nil) != (b.language == nil) { return a.language != nil }
      return lhs < rhs
    }
    var result = ordered.flatMap { key in (groups[key] ?? []).map { $0.0 } }
    if hasOriginal && !result.contains(where: { $0.audioRole == "Original" }) {
      throw DownloadError(
        "The original audio isn’t available in an MP4-compatible format. No dubbed track was selected."
      )
    }
    if result.first?.audioRole == "Dubbed" || result.first?.audioRole == "Audio description" {
      result = result.filter { $0.audioRole != "Dubbed" && $0.audioRole != "Audio description" }
    }
    guard !result.isEmpty else {
      throw DownloadError("No compatible MP4 video was found. Try another permitted video link.")
    }
    return Catalog(title: title, thumbnail: thumb, duration: duration, choices: result, entries: [])
  }
}
