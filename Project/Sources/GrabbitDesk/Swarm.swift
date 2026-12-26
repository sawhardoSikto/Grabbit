import Foundation
import Observation

public struct TorrentFile: Decodable, Sendable, Identifiable {
  public let id: Int
  public let name: String
  public let size: Int64
}
private struct StatusLine: Decodable, Sendable {
  let stalled: Bool?
  let uploaded: Int64?
  let received: Int64?
  let state: String
  let title: String?
  let files: [TorrentFile]?
  let trackers: [String]?
  let peers: Int?
  let seeds: Int?
  let up: Int?
  let down: Int?
  let done: Int64?
  let total: Int64?
}

@MainActor @Observable public final class Swarm: Identifiable {
  public nonisolated let id: UUID
  public let folder: URL
  public var title = "Getting metadata…"
  public var state = "Preparing libtorrent…"
  public var files = [TorrentFile]()
  public var selected = Set<Int>()
  public var trackers = [String]()
  public var up = 0
  public var down = 0
  public var seeds = 0
  public var peers = 0
  public var upload = 0
  public var download = 0
  public var done: Int64 = 0
  public var total: Int64 = 0
  public var seed = false
  public var category = ""
  public var tags = [String]()
  public var sourceDigest = ""
  public var added = Date()
  public var stalled = false
  public var received: Int64 = 0
  public var uploaded: Int64 = 0
  public private(set) var dormant = false
  var savedSelection: Set<Int>?
  public private(set) var pendingStart = false
  public func cancelPending() { pendingStart = false }
  public init(record: TorrentRecord) {
    id = record.id
    folder = record.folder
    dormant = true
    restoreFields(record)
    title = record.name
    done = record.done
    total = record.total
    state =
      FileManager.default.fileExists(atPath: folder.path)
      ? (record.completed ? "Complete" : "Paused") : "Missing files"
  }
  private func restoreFields(_ record: TorrentRecord) {
    category = record.category
    tags = record.tags
    added = record.added
    download = record.download
    upload = record.upload
    sourceDigest = record.sourceDigest
    savedSelection = record.selected
  }
  public var active = false
  public var ended = false
  @ObservationIgnored private let pipe = Pipe()
  @ObservationIgnored private let child = Process()
  public init(
    source: String, destination: URL, python: URL, script: URL, jobID: UUID = UUID(),
    restore: Bool = false, previous: TorrentRecord? = nil, resumeAfterMetadata: Bool = false
  ) throws {
    self.id = jobID
    folder = destination.appendingPathComponent("Grabbit-" + id.uuidString)
    if let previous {
      restoreFields(previous)
      pendingStart = resumeAfterMetadata && !(previous.selected?.isEmpty ?? true)
    }
    let out = Pipe()
    child.executableURL = python
    child.arguments = ["-I", "-B", "-u", script.path]
    child.standardInput = pipe
    child.standardOutput = out
    child.standardError = FileHandle.nullDevice
    try child.run()
    write(["source": source, "folder": folder.path, "restore": restore])
    let reader = out.fileHandleForReading
    Task.detached { [weak self] in
      var buffer = Data()
      while true {
        let data = reader.availableData
        if data.isEmpty { break }
        buffer.append(data)
        if buffer.count > 32 * 1024 * 1024 { break }
        while let nl = buffer.firstIndex(of: 10) {
          if let update = try? JSONDecoder().decode(StatusLine.self, from: buffer[..<nl]) {
            await self?.apply(update)
          }
          buffer.removeSubrange(...nl)
        }
      }
      await self?.finish()
    }
  }
  private func apply(_ line: StatusLine) {
    state = line.state
    if let list = line.files {
      files = list
      let all = Set(list.map(\.id))
      selected = savedSelection?.intersection(all) ?? all
      let resume = pendingStart && selected == savedSelection
      savedSelection = nil
      pendingStart = false
      if resume { send("start") }
      trackers = line.trackers ?? []
      title = line.title ?? "Torrent"
    }
    stalled = line.stalled ?? false
    if let n = line.uploaded { uploaded = n }
    if let n = line.received { received = n }
    peers = line.peers ?? 0
    seeds = line.seeds ?? 0
    down = line.down ?? 0
    up = line.up ?? 0
    done = line.done ?? done
    total = line.total ?? total
    active = ["Checking", "Downloading", "Seeding"].contains(state)
  }
  private func finish() {
    if active || state == "Choose files" || state == "Paused" || state.hasPrefix("Preparing") {
      state = "Torrent process stopped. Check Python and your internet connection."
    }
    pendingStart = false
    ended = true
    active = false
  }
  private func write(_ value: [String: Any]) {
    do {
      guard child.isRunning else {
        finish()
        return
      }
      var data = try JSONSerialization.data(withJSONObject: value)
      data.append(10)
      try pipe.fileHandleForWriting.write(contentsOf: data)
    } catch { finish() }
  }
  public func send(_ op: String) {
    guard !dormant else { return }
    write(["op": op, "ids": Array(selected), "up": upload, "down": download, "seed": seed])
  }
  public func close() {
    guard !dormant else { return }
    try? pipe.fileHandleForWriting.close()
  }
}
