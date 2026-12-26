import Foundation

public enum TorrentFilter: String, CaseIterable, Sendable {
  case all = "All"
  case downloading = "Downloading"
  case seeding = "Seeding"
  case complete = "Completed"
  case running = "Running"
  case stopped = "Stopped"
  case active = "Active"
  case inactive = "Inactive"
  case stalled = "Stalled"
  case checking = "Checking"
  case ready = "Choose files"
  case error = "Errored"
  public func matches(_ r: TorrentRow) -> Bool {
    switch self {
    case .all: true
    case .downloading: r.state == "Downloading"
    case .seeding: r.state == "Seeding"
    case .complete:
      r.state == "Complete" || r.state == "Seeding"
        || (r.total > 0 && r.done >= r.total && !r.failed)
    case .running: r.running
    case .stopped: !r.running && !r.failed && !r.loading
    case .active: r.running && (r.down > 0 || r.up > 0)
    case .inactive: !TorrentFilter.active.matches(r)
    case .stalled: r.stalled
    case .checking: r.state == "Checking"
    case .ready: r.state == "Choose files"
    case .error: r.failed
    }
  }
}
public enum TorrentSearch: String, CaseIterable, Sendable {
  case name = "Name"
  case category = "Category"
  case tag = "Tag"
  case tracker = "Tracker"
  case status = "Status"
}
public struct TorrentRow: Identifiable, Sendable, Equatable {
  public let id: UUID
  public let name: String
  public let state: String
  public let category: String
  public let tags: [String]
  public let trackers: [String]
  public let down: Int
  public let up: Int
  public let peers: Int
  public let seeds: Int
  public let done: Int64
  public let total: Int64
  public let running: Bool
  public let failed: Bool
  public let loading: Bool
  public let stalled: Bool
  public var progress: Double {
    total > 0 ? min(1, max(0, Double(done) / Double(total))) : (state == "Complete" ? 1 : 0)
  }
  public var label: String {
    if failed { return state == "Missing files" ? state : "Errored" }
    if stalled { return "Stalled" }
    if loading { return "Metadata" }
    return state
  }
  public var eta: Int {
    guard down > 0, total > done else { return Int.max }
    return Int(ceil(Double(total - done) / Double(down)))
  }
  public func matches(_ query: String, by field: TorrentSearch) -> Bool {
    let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
    if term.isEmpty { return true }
    let text: String
    switch field {
    case .name: text = name
    case .category: text = category
    case .tag: text = tags.joined(separator: " ")
    case .tracker: text = trackers.joined(separator: " ")
    case .status: text = label
    }
    return text.localizedStandardContains(term)
  }
}

// A dormant row has no process or network activity. The original input lives in Keychain.
public struct TorrentRecord: Codable, Sendable {
  public let id: UUID
  public let folder: URL
  public let name: String
  public let category: String
  public let tags: [String]
  public let selected: Set<Int>?
  public let done: Int64
  public let total: Int64
  public let upload: Int
  public let download: Int
  public let completed: Bool
  public let sourceDigest: String
  public let added: Date
  @MainActor public init(_ job: Swarm) {
    id = job.id
    folder = job.folder
    name = job.title
    category = job.category
    tags = job.tags
    selected = job.files.isEmpty ? job.savedSelection : job.selected
    done = job.done
    total = job.expected
    upload = job.upload
    download = job.download
    completed = job.state == "Complete" || job.state == "Seeding"
    sourceDigest = job.sourceDigest
    added = job.added
  }
}
extension Swarm {
  public var expected: Int64 {
    if active || files.isEmpty { return total }
    return files.reduce(Int64(0)) { n, f in selected.contains(f.id) ? n + f.size : n }
  }
  public var row: TorrentRow {
    let error = ended || state == "Insufficient disk space" || state == "Missing files"
    return TorrentRow(
      id: id, name: title, state: state, category: category, tags: tags, trackers: trackers,
      down: active ? down : 0, up: active ? up : 0, peers: active ? peers : 0,
      seeds: active ? seeds : 0,
      done: done, total: expected, running: active, failed: error,
      loading: files.isEmpty && !error && !dormant, stalled: stalled)
  }
  public var canStart: Bool { !active && !ended && (dormant || !selected.isEmpty) }
  public func setLabels(_ name: String, tags raw: String) {
    category = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
    var values = [String]()
    for part in raw.split(separator: ",") {
      let tag = String(part.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
      if !tag.isEmpty && !values.contains(tag) { values.append(tag) }
    }
    tags = Array(values.prefix(24))
  }
}

// The Mac table uses these keys for both column identifiers and sort events.
public enum TorrentColumn: String, CaseIterable, Sendable {
  case name = "Name"
  case size = "Size"
  case progress = "Progress"
  case status = "Status"
  case seeds = "Seeds"
  case peers = "Peers"
  case down = "Down"
  case up = "Up"
  case eta = "ETA"

  public func sorted(_ rows: [TorrentRow], ascending: Bool) -> [TorrentRow] {
    rows.sorted { left, right in
      let a = ascending ? left : right
      let b = ascending ? right : left
      switch self {
      case .name: return a.name.localizedStandardCompare(b.name) == .orderedAscending
      case .size: return a.total < b.total
      case .progress: return a.progress < b.progress
      case .status: return a.label.localizedStandardCompare(b.label) == .orderedAscending
      case .seeds: return a.seeds < b.seeds
      case .peers: return a.peers < b.peers
      case .down: return a.down < b.down
      case .up: return a.up < b.up
      case .eta: return a.eta < b.eta
      }
    }
  }
}
