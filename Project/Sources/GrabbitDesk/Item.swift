import Foundation
import GrabbitEngine
import GrabbitMedia

public enum Group: String, CaseIterable, Codable, Sendable {
  case all = "All Downloads"
  case torrent = "Torrents"
  case music = "Music"
  case archive = "Compressed"
  case video = "Videos"
  case
    program = "Programs"
  case document = "Documents"
  case apk = "APKs"
  case image = "Images"
  case
    unfinished = "Unfinished"
  case finished = "Finished"
  public static var categories: [Group] {
    [.torrent, .music, .archive, .video, .program, .document, .apk, .image]
  }
  public var icon: String {
    switch self {
    case .all: "square.stack"
    case .torrent: "arrow.down.circle"
    case .music: "music.note"
    case .archive: "doc.zipper"
    case .video: "video"
    case .program: "macwindow"
    case .document: "doc.text"
    case .apk: "app.badge"
    case .image: "photo"
    case .unfinished: "folder.badge.minus"
    case .finished: "folder.badge.checkmark"
    }
  }
  public static func classify(_ url: URL, mime: String) -> Group? {
    switch url.pathExtension.lowercased() {
    case "aac", "flac", "m4a", "ogg", "wav", "opus", "mp3", "aiff": return .music
    case "zip", "7z", "gz", "bz2", "rar", "dmgzip", "tar", "xz", "zst": return .archive
    case "mov", "mpg", "mp4", "mkv", "webm", "m4v", "avi", "mpeg": return .video
    case "dmg", "pkg", "app", "exe", "msi", "iso", "deb", "rpm", "jar": return .program
    case "txt", "rtf", "pages", "docx", "ppt", "pptx", "doc", "pdf", "md", "csv", "xls", "xlsx",
      "epub", "numbers":
      return .document
    case "apk", "apks", "xapk": return .apk
    case "webp", "png", "jpg", "jpeg", "tiff", "gif", "heic", "avif", "svg", "bmp": return .image
    default: break
    }
    if mime.hasPrefix("image/") { return .image }
    if mime.hasPrefix("audio/") { return .music }
    if mime.hasPrefix("video/") { return .video }
    if mime.hasPrefix("text/") || mime == "application/pdf" { return .document }
    if mime == "application/zip" { return .archive }
    return nil
  }
}
public enum Stage: String, Codable, Sendable {
  case queued = "Queued"
  case connecting = "Connecting"
  case downloading = "Downloading"
  case
    stopping = "Stopping"
  case paused = "Paused"
  case merging = "Merging"
  case verifying = "Verifying"
  case complete = "Complete"
  case failed = "Failed"
  public var busy: Bool {
    [.queued, .connecting, .downloading, .merging, .verifying, .stopping].contains(self)
  }
  public var resumable: Bool { self == .paused || self == .failed }
}
public enum Field: String, CaseIterable, Sendable {
  case name = "Name"
  case size = "Size"
  case status = "Status"
  case remaining = "Time Left"
  case modified = "Last Modification"
}
public struct Item: Codable, Identifiable, Equatable, Sendable {
  public let id: UUID
  public let file: URL
  public let mime: String
  public let group: Group?
  public var stage: Stage = .queued
  public var bytes: Int64 = 0
  public var total: Int64?
  public var rate: Double = 0
  public var error: String?
  public var modified = Date()
  public var connections: Int
  public var checksum: String?
  public var identity: String?
  public var lane: Lane?
  public var scheduled: Bool?
  public var limitKB: Int?
  public var media: VideoChoice?
  public var transferDetail: String?
  public var torrentName: String?
  public var torrentState: String?
  public var name: String { torrentName ?? file.lastPathComponent }
  public var statusLabel: String { torrentState ?? stage.rawValue }
  public static func megabytes(_ bytes: Int64) -> String {
    String(format: "%.2f", Double(bytes) / 1_000_000)
  }
  public var transferLabel: String {
    let percent = fraction.map { "\(min(stage == .downloading ? 99 : 100, Int(100 * $0)))% · " } ?? ""
    let target = total.map { " / " + Self.megabytes($0) } ?? ""
    return percent + Self.megabytes(bytes) + target + " MB"
  }
  // UI projection only. The torrent worker remains the only owner of its state.
  @MainActor public init(swarm: Swarm) {
    let r = swarm.row
    id = r.id
    file = swarm.folder
    mime = "application/x-bittorrent"
    group = .torrent
    connections = 0
    modified = swarm.added
    torrentName = r.name
    torrentState = r.label
    bytes = max(0, r.done)
    total = r.total > 0 ? r.total : nil
    rate = Double(r.down)
    if r.failed { stage = .failed; error = r.state }
    else if r.state == "Complete" || r.state == "Seeding" { stage = .complete }
    else if r.loading { stage = .connecting }
    else if r.state == "Checking" { stage = .verifying }
    else if r.running { stage = .downloading }
    else { stage = .paused }
  }
  public var part: URL { URL(fileURLWithPath: file.path + ".grabbit") }
  public var fraction: Double? {
    guard let total, total > 0 else { return nil }
    return min(1, max(0, Double(bytes) / Double(total)))
  }
  public var eta: Int? {
    guard stage == .downloading, let total, rate > 0, total > bytes else { return nil }
    return Int(min(86400 * 365, ceil(Double(total - bytes) / rate)))
  }
  public init(file: URL, mime: String, total: Int64?, connections: Int = 8, checksum: String? = nil)
  {
    id = UUID()
    self.file = file.standardizedFileURL
    self.mime = mime
    self.total = total
    self.group = Group.classify(file, mime: mime)
    self.connections = connections
    self.checksum = checksum
  }
  public func matches(_ section: Group) -> Bool {
    switch section {
    case .all: true
    case .unfinished: stage != .complete
    case .finished: stage == .complete
    default: group == section
    }
  }
  public static func filtered(
    _ rows: [Item], group: Group, query: String, field: Field?, ascending: Bool
  ) -> [Item] {
    let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
    var out = rows.filter {
      $0.matches(group) && (text.isEmpty || $0.name.localizedStandardContains(text))
    }
    guard let field else { return out }
    out.sort { lhs, rhs in
      let (a, b) = ascending ? (lhs, rhs) : (rhs, lhs)
      switch field {
      case .name: return a.name.localizedStandardCompare(b.name) == .orderedAscending
      case .size: return (a.total ?? -1) < (b.total ?? -1)
      case .status: return a.statusLabel < b.statusLabel
      case .remaining: return (a.eta ?? Int.max) < (b.eta ?? Int.max)
      case .modified: return a.modified < b.modified
      }
    }
    return out
  }
}
public func fileIdentity(_ url: URL) -> String? {
  guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
    attrs[.type] as? FileAttributeType == .typeRegular,
    let volume = attrs[.systemNumber] as? NSNumber,
    let inode = attrs[.systemFileNumber] as? NSNumber
  else { return nil }
  return "\(volume):\(inode)"
}
public func readable(_ error: any Error) -> String {
  if let reason = error as? DownloadError {
    return reason.description.replacingOccurrences(of: "--restart", with: "Restart")
      .replacingOccurrences(of: "--refresh", with: "Update Link")
  }
  return "Could not access local storage. Check the folder, free space and permissions."
}
