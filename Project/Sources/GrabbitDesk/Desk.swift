import Foundation
import GrabbitEngine
import GrabbitMedia
import Observation

@MainActor @Observable public final class Desk {
  public private(set) var items: [Item]
  public var selected = Set<UUID>()
  public var group: Group = .all { didSet { if group != oldValue { selected.removeAll() } } }
  public var search = "" { didSet { selected.formIntersection(visible.map(\.id)) } }
  public var order: Field?
  public var ascending = true
  public var warning: String?
  public private(set) var terminating = false
  public private(set) var deleting = false
  @ObservationIgnored private var workers: [UUID: Task<Void, Never>] = [:]
  @ObservationIgnored private var pending: [(UUID, Options)] = []
  @ObservationIgnored private var runs: [UUID: UUID] = [:]
  @ObservationIgnored private var savedAt: [UUID: Date] = [:]
  private let history: History
  private let vault: any LinkVault
  private let engine: DownloadEngine
  public private(set) var maximum: Int
  public var startLane: Lane = .regular
  public var plan = WindowPlan()
  public var keepAwake = true
  public var onFinish: (@MainActor (Item, Bool) -> Void)?
  private var openWindow = false
  public func capacity(_ value: Int) {
    maximum = min(16, max(1, value))
    pump()
  }
  public func assign(_ ids: Set<UUID>, lane: Lane, limitKB: Int? = nil) {
    for id in ids {
      guard let i = index(id), items[i].stage != .complete else { continue }
      items[i].lane = lane
      items[i].scheduled = lane == .timed
      if let limitKB { items[i].limitKB = min(1_000_000, max(0, limitKB)) }
      persist(i)
    }
    tick()
  }
  public func tick(_ date: Date = Date()) {
    openWindow = plan.permits(date)
    let armed = items.filter { $0.scheduled == true && $0.lane == .timed && $0.stage != .complete }
    if !openWindow {
      pause(Set(armed.filter { $0.stage.busy }.map(\.id)), manual: false)
    } else {
      for row in armed.reversed() where row.stage == .paused { enqueue(row.id) }
    }
    pump()
  }
  private let video: VideoEngine
  public init(
    root: URL, vault: any LinkVault, maximum: Int = 3, globalKB: Int = 0,
    video: VideoEngine = VideoEngine()
  )
    throws
  {
    self.video = video
    self.vault = vault
    history = try History(root)
    self.maximum = max(1, maximum)
    engine = try DownloadEngine(
      stateDirectory: root.appendingPathComponent("Engine"), maxConcurrent: 16,
      globalBytesPerSecond: Int64(min(1_000_000, max(0, globalKB))) * 1024)
    items = try history.read()
  }
  public func reconcile() async {
    for row in items where row.stage.resumable && row.media == nil {
      let count = try? await engine.checkpointBytes(for: row.file)
      guard let i = index(row.id), items[i].stage.resumable else { continue }
      if let count {
        items[i].bytes = count
      } else if row.identity != nil, fileIdentity(row.file) == row.identity {
        items[i].stage = .complete
        items[i].bytes = row.total ?? row.bytes
        items[i].error = nil
        persist(i)
      }
    }
  }
  public var swarms = [Swarm]()
  public var visible: [Item] {
    var rows = items
    if !swarms.isEmpty {
      rows += swarms.map { Item(swarm: $0) }
      if order == nil { rows.sort { $0.modified > $1.modified } }
    }
    return Item.filtered(rows, group: group, query: search, field: order, ascending: ascending)
  }
  public var chosen: [Item] { items.filter { selected.contains($0.id) } }
  public var active: Bool { items.contains(where: { $0.stage.busy }) }
  public var speed: Double { items.reduce(0) { $0 + $1.rate } }
  public var counts: [Group: Int] {
    var map: [Group: Int] = [.all: items.count + swarms.count, .torrent: swarms.count]
    for job in swarms {
      map[Item(swarm: job).stage == .complete ? .finished : .unfinished, default: 0] += 1
    }
    for row in items {
      if let group = row.group { map[group, default: 0] += 1 }
      map[row.stage == .complete ? .finished : .unfinished, default: 0] += 1
    }
    return map
  }
  public func selectAll() { selected = Set(visible.map(\.id)) }
  public func filter(_ section: Group) {
    group = section
    search = ""
  }
  private func index(_ id: UUID) -> Int? { items.firstIndex { $0.id == id } }
  private func persist(_ i: Int) {
    do {
      try history.put(items[i])
      savedAt[items[i].id] = Date()
    } catch { warning = readable(error) }
  }
  public func inspect(_ source: Source) async throws -> Metadata {
    try await engine.metadata(for: source, retries: 1)
  }
  public func inspect(_ link: String) async throws -> Metadata {
    try await engine.metadata(for: Source(link), retries: 1)
  }
  public func add(
    _ link: String, metadata: Metadata, destination: URL, connections: Int = 8,
    checksum: String? = nil, configured: Source? = nil, limitKB: Int = 0
  ) throws {
    guard !terminating, destination.isFileURL, (1...16).contains(connections) else {
      throw DownloadError("Invalid destination or connection count.")
    }
    let source = try configured ?? Source(link)
    var item = Item(
      file: destination, mime: metadata.type, total: metadata.length, connections: connections,
      checksum: checksum)
    item.limitKB = min(1_000_000, max(0, limitKB))
    try submit(item, source: source)
  }
  public func inspectVideo(_ link: String) async throws -> Catalog {
    try await video.inspect(Source(link))
  }
  public func addMedia(_ link: String, choice: VideoChoice, destination: URL) throws {
    guard !terminating, destination.isFileURL, destination.pathExtension.lowercased() == choice.ext
    else { throw DownloadError("Choose a valid media destination.") }
    var item = Item(
      file: destination, mime: (choice.audioOnly ? "audio/" : "video/") + choice.ext,
      total: choice.estimated, connections: 1)
    item.media = choice
    try submit(item, source: Source(link))
  }
  private func submit(_ original: Item, source: Source) throws {
    var item = original
    item.lane = startLane
    item.scheduled = startLane == .timed
    let path = item.file.path
    guard !FileManager.default.fileExists(atPath: path),
      !items.contains(where: { $0.file.path.caseInsensitiveCompare(path) == .orderedSame })
    else {
      throw DownloadError("This name is already in use. Choose a different filename.")
    }
    try vault.save(source, id: item.id)
    do { try history.put(item) } catch {
      try? vault.remove(item.id)
      throw error
    }
    items.insert(item, at: 0)
    filter(.all)
    selected = [item.id]
    enqueue(item.id)
  }
  public func resume(_ ids: Set<UUID>, restart: Bool = false) {
    guard !terminating, !deleting else { return }
    for row in items where ids.contains(row.id) && row.stage.resumable {
      if row.lane == .timed, let i = index(row.id) { items[i].scheduled = true }
      enqueue(row.id, restart: restart)
    }
  }
  public func replaceLink(_ id: UUID, link: String, digest: String?) throws {
    guard !deleting, let i = index(id), items[i].stage.resumable else {
      throw DownloadError("Stop the download before updating its link.")
    }
    guard items[i].media == nil else {
      throw DownloadError("Add the refreshed video link as a new download.")
    }
    if let digest {
      guard digest.count == 64, digest.allSatisfy({ $0.isHexDigit }) else {
        throw DownloadError("Check the SHA-256 value.")
      }
    }
    try vault.save(Source(link), id: id)
    if let digest { items[i].checksum = digest.lowercased() }
    enqueue(id, refresh: true)
  }
  private func enqueue(_ id: UUID, restart: Bool = false, refresh: Bool = false) {
    guard let i = index(id), !terminating else { return }
    var options = Options()
    options.connections = items[i].connections
    options.checksum = items[i].checksum
    options.restart = restart
    options.refresh = refresh
    items[i].stage = .queued
    items[i].error = nil
    persist(i)
    if items[i].lane == .timed && !openWindow && !restart && !refresh {
      items[i].stage = .paused
      persist(i)
      return
    }
    pending.append((id, options))
    pump()
  }
  private func pump() {
    while !terminating && workers.count < maximum && !pending.isEmpty {
      let ranks = Dictionary(uniqueKeysWithValues: items.map { ($0.id, ($0.lane ?? .regular)) })
      guard
        let next = pending.indices.filter({ openWindow || ranks[pending[$0].0] != .timed }).min(
          by: {
            (ranks[pending[$0].0]?.rank ?? 1) < (ranks[pending[$1].0]?.rank ?? 1)
          })
      else { return }
      let (id, original) = pending.remove(at: next)
      var options = original
      guard let i = index(id) else { continue }
      options.bytesPerSecond = Int64(items[i].limitKB ?? 0) * 1024
      options.keepAwake = keepAwake
      let token = UUID()
      runs[id] = token
      items[i].stage = .connecting
      let url = items[i].file
      let choice = items[i].media
      workers[id] = Task { [self, options] in
        var reason: String?
        var succeeded = false
        do {
          try Task.checkCancellation()
          let source = try vault.load(id)
          let (stream, sink) = AsyncStream<ProgressEvent>.makeStream(
            bufferingPolicy: .bufferingNewest(8))
          let observer = Task { @MainActor in
            for await event in stream { self.update(event, id: id, token: token) }
          }
          do {
            if let choice {
              try await video.download(source, choice: choice, to: url) { event in sink.yield(event)
              }
            } else {
              try await engine.download(source, to: url, options: options) { event in
                sink.yield(event)
              }
            }
            sink.finish()
            await observer.value
            succeeded = true
          } catch {
            sink.finish()
            await observer.value
            throw error
          }
        } catch is CancellationError {} catch {
          if !Task.isCancelled { reason = readable(error) }
        }
        finish(id, success: succeeded, reason: reason)
      }
    }
  }
  private func update(_ event: ProgressEvent, id: UUID, token: UUID) {
    guard runs[id] == token, let i = index(id) else { return }
    items[i].transferDetail = event.detail
    if let total = event.total { items[i].total = total }
    if event.phase != .connecting { items[i].bytes = event.bytes }
    if items[i].stage != .stopping {
      switch event.phase {
      case .connecting: items[i].stage = .connecting
      case .downloading: items[i].stage = .downloading
      case .merging: items[i].stage = .merging
      case .verifying, .complete: items[i].stage = .verifying
      case .paused: items[i].stage = .stopping
      }
      items[i].rate = event.bytesPerSecond
    }
    let needsIdentity =
      items[i].media == nil && items[i].identity == nil && event.phase == .downloading
    if needsIdentity { items[i].identity = fileIdentity(items[i].part) }
    if needsIdentity || Date().timeIntervalSince(savedAt[id] ?? .distantPast) > 2 { persist(i) }
  }
  private func finish(_ id: UUID, success: Bool, reason: String?) {
    workers[id] = nil
    runs[id] = nil
    if let i = index(id) {
      items[i].stage = success ? .complete : (reason == nil ? .paused : .failed)
      items[i].transferDetail = nil
      items[i].error = reason
      items[i].rate = 0
      items[i].modified = Date()
      if !success && items[i].media != nil {
        items[i].bytes = 0
        items[i].total = items[i].media?.estimated
      }
      if success {
        items[i].scheduled = false
        items[i].identity = fileIdentity(items[i].file)
        if let attr = try? FileManager.default.attributesOfItem(atPath: items[i].file.path),
          let actual = attr[.size] as? NSNumber {
          items[i].bytes = actual.int64Value
          items[i].total = actual.int64Value
        }
      }
      persist(i)
      if success {
        do { try vault.remove(id) } catch { warning = readable(error) }
        if !terminating { onFinish?(items[i], !active) }
      }
    }
    pump()
  }
  public func pause(_ ids: Set<UUID>, manual: Bool = true) {
    if manual {
      for id in ids {
        if let i = index(id), items[i].scheduled == true {
          items[i].scheduled = false
          persist(i)
        }
      }
    }
    pending.removeAll { ids.contains($0.0) }
    for id in ids {
      guard let i = index(id), items[i].stage.busy else { continue }
      items[i].rate = 0
      if let task = workers[id] {
        items[i].stage = .stopping
        task.cancel()
      } else {
        items[i].stage = .paused
        persist(i)
      }
    }
  }
  public func pauseAll() { pause(Set(items.filter { $0.stage.busy }.map(\.id))) }
  public func shutdown() async {
    terminating = true
    pause(Set(items.filter { $0.stage.busy }.map(\.id)), manual: false)
    let tasks = Array(workers.values)
    for task in tasks { await task.value }
  }
  public func remove(_ ids: Set<UUID>, trash: Bool) async throws {
    guard !deleting, !items.contains(where: { ids.contains($0.id) && $0.stage.busy }) else {
      throw DownloadError("Stop the selected downloads first.")
    }
    deleting = true
    defer { deleting = false }
    for row in items where ids.contains(row.id) {
      if trash {
        #if os(macOS)
          if row.stage == .complete {
            guard let identity = row.identity, fileIdentity(row.file) == identity else {
              throw DownloadError(
                "The file has moved or changed. No action was taken on this file.")
            }
            try FileManager.default.trashItem(at: row.file, resultingItemURL: nil)
          } else if row.media == nil && FileManager.default.fileExists(atPath: row.part.path) {
            try await engine.trashPartial(for: row.file)
          }
        #else
          throw DownloadError("Trash is available only on macOS.")
        #endif
      }
      try vault.remove(row.id)
      try history.remove(row.id)
      items.removeAll { $0.id == row.id }
      selected.remove(row.id)
      savedAt.removeValue(forKey: row.id)
    }
  }
}
