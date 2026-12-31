import Foundation
import GrabbitSystem

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

// Concurrent URLSession delegate queues share a byte budget. No lock is held while waiting.
final class Budget: @unchecked Sendable {
  private let lock = NSLock()
  private var deadline = ProcessInfo.processInfo.systemUptime
  let limit: Int64
  init(_ rate: Int64) { limit = rate }
  func reserve(_ count: Int) -> Double {
    guard limit > 0 else { return 0 }
    return lock.withLock {
      deadline = max(ProcessInfo.processInfo.systemUptime, deadline) + Double(count) / Double(limit)
      return deadline
    }
  }
}

// Every mutable field is accessed under lock. Re-splitting and positional writes
// use that same lock so an old request cannot write into reassigned bytes.
private final class Ledger: @unchecked Sendable {
  private let lock = NSLock()
  private var state: Record
  private var claimed = Set<Int>()
  private var requested = [Int: Int64]()
  func retrying(_ seconds: Double) {
    lock.withLock {
      progress(
        ProgressEvent(
          phase: .downloading, bytes: state.bytes, total: state.length,
          bytesPerSecond: 0, detail: "Retry in " + String(Int(ceil(seconds))) + "s"))
    }
  }
  private let output: Output
  private let local: Budget
  private let global: Budget
  private var accumulated: Int64 = 0
  private var lastSave = ProcessInfo.processInfo.systemUptime
  private var lastUpdate = ProcessInfo.processInfo.systemUptime
  private var previous: Int64
  private let progress: ProgressSink
  init(
    _ record: Record, output: Output, global: Budget, local: Budget,
    progress: @escaping ProgressSink
  ) {
    self.state = record
    self.output = output
    self.local = local
    self.global = global
    self.progress = progress
    previous = record.bytes
  }
  func claim() throws -> Int? {
    try lock.withLock {
      if let index = state.spans.indices.first(where: {
        state.spans[$0].remaining > 0 && !claimed.contains($0)
      }) {
        claimed.insert(index)
        return index
      }
      // Estimate the slowest finishing worker by remaining bytes. The tail
      // is handed to an idle worker only if both halves are worthwhile.
      guard state.ranged,
        let i = claimed.max(by: { state.spans[$0].remaining < state.spans[$1].remaining }),
        state.spans[i].remaining >= 512 * 1024, state.spans.count < 2048
      else { return nil }
      let oldEnd = state.spans[i].end
      // Splitting an in-flight HTTP response creates duplicate tail requests and wastes retries.
      let boundary = max(requested[i] ?? 0, oldEnd - state.spans[i].remaining / 2)
      guard oldEnd - boundary >= 256 * 1024 else { return nil }
      state.spans[i].end = boundary
      let index = state.spans.count
      state.spans.append(Span(start: boundary, cursor: boundary, end: oldEnd))
      claimed.insert(index)
      try save()
      return index
    }
  }
  func requestSpan(_ index: Int) throws -> Span {
    try lock.withLock {
      if !state.ranged && state.spans[index].cursor != 0 {
        state.spans[index].cursor = 0
        previous = 0
        try save()
        guard ftruncate(output.fd, 0) == 0 else { throw DownloadError("Cannot reset stream.") }
      }
      // URLSession may enqueue data faster than disk writes. Issue a bounded
      // range per request, even when the worker owns a multi-GiB span.
      var slice = state.spans[index]
      // A small final window leaves work for idle workers without overlapping active requests.
      let tail = state.spans.count > 1 && slice.remaining <= 4_194_304
      let window: Int64 = (local.limit > 0 || global.limit > 0) ? 262144 : (tail ? 1_048_576 : 4_194_304)
      if state.ranged && slice.remaining > window { slice.end = slice.cursor + window }
      requested[index] = slice.end
      return slice
    }
  }
  func finish(_ index: Int, requestedEnd: Int64) throws -> Bool {
    try lock.withLock {
      if state.length != nil
        && state.spans[index].cursor < min(requestedEnd, state.spans[index].end)
      {
        throw Transient(message: "Response ended early.")
      }
      if state.length == nil {
        state.length = state.spans[index].cursor
        state.spans[index].end = state.spans[index].cursor
      }
      if state.spans[index].remaining != 0 { return false }
      requested[index] = nil
      claimed.remove(index)
      return true
    }
  }
  func write(_ data: Data, index: Int, requestedEnd: Int64, cancelled: @Sendable () -> Bool) throws
    -> Bool
  {
    let deadline = max(local.reserve(data.count), global.reserve(data.count))
    while deadline > ProcessInfo.processInfo.systemUptime {
      if cancelled() { throw CancellationError() }
      Thread.sleep(
        forTimeInterval: max(0, min(0.05, deadline - ProcessInfo.processInfo.systemUptime)))
    }
    return try lock.withLock {
      let span = state.spans[index]
      guard data.count <= requestedEnd - span.cursor else {
        throw DownloadError("Body exceeds requested length.")
      }
      let amount = min(Int(span.remaining), data.count)
      if amount == 0 { return false }
      try data.withUnsafeBytes { raw in
        var count = 0
        while count < amount {
          let n = pwrite(
            output.fd, raw.baseAddress!.advanced(by: count), amount - count,
            off_t(span.cursor) + off_t(count))
          if n < 0 && errno == EINTR { continue }
          guard n > 0 else {
            throw DownloadError("Write failed. Check free space and disk permissions.")
          }
          count += n
        }
      }
      state.spans[index].cursor += Int64(amount)
      accumulated += Int64(amount)
      let now = ProcessInfo.processInfo.systemUptime
      if accumulated >= 32 * 1024 * 1024 || now - lastSave >= 0.5 { try save() }
      if now - lastUpdate >= 0.25 || state.spans[index].remaining == 0 {
        let total = state.bytes
        let rate = Double(total - previous) / max(0.001, now - lastUpdate)
        lastUpdate = now
        previous = total
        progress(
          ProgressEvent(
            phase: .downloading, bytes: total, total: state.length, bytesPerSecond: rate))
      }
      return !(state.spans[index].remaining == 0 && span.end < requestedEnd)
    }
  }
  private func save() throws {
    try output.checkpoint(state)
    accumulated = 0
    lastSave = ProcessInfo.processInfo.systemUptime
  }
  func flush() throws -> Record {
    try lock.withLock {
      try save()
      return state
    }
  }
}

private func validate(_ response: HTTPURLResponse, meta: Metadata, span: Span) throws {
  guard [200, 206].contains(response.statusCode) else { throw statusFailure(response.statusCode) }
  try response.validateContent()
  guard response.resourceID == meta.identity, response.strongValidator == meta.validator else {
    throw DownloadError("Remote file changed during transfer. Partial preserved.")
  }
  if meta.resumable, let length = meta.length {
    guard response.statusCode == 206,
      response.header("Content-Range") == "bytes \(span.cursor)-\(span.end-1)/\(length)",
      response.expectedContentLength < 0 || response.expectedContentLength == span.remaining
    else {
      throw DownloadError("Invalid range or server ignored the range. Partial preserved.")
    }
  } else {
    guard response.statusCode == 200,
      meta.length == nil || response.expectedContentLength < 0
        || response.expectedContentLength == meta.length
    else {
      throw DownloadError("Unexpected length or status for a single stream.")
    }
  }
}

private struct Worker: Sendable {
  let source: Source
  let meta: Metadata
  let ledger: Ledger
  let retries: Int
  let gate: HostGate
  func run() async throws {
    while let i = try ledger.claim() {
      var done = false
      while !done {
        done = try await retry(attempts: retries, throttle: gate, onRetry: { ledger.retrying($0) })
        {
          let span = try ledger.requestSpan(i)
          if span.remaining > 0 {
            let r = meta.resumable ? "bytes=\(span.cursor)-\(span.end-1)" : nil
            let request = try source.request(
              range: r, validator: meta.resumable ? meta.validator : nil)
            _ = try await fetch(
              request, validate: { try validate($0, meta: meta, span: span) },
              receive: { data, cancelled in
                try ledger.write(data, index: i, requestedEnd: span.end, cancelled: cancelled)
              })
          }
          return try ledger.finish(i, requestedEnd: span.end)
        }
      }
      try Task.checkCancellation()
    }
  }
}

public actor DownloadEngine {
  private let journal: Journal
  private let root: URL
  private let global: Budget
  private let maxConcurrent: Int
  private var active = 0
  private var waiting: [CheckedContinuation<Void, Never>] = []
  private var gates: [String: HostGate] = [:]
  public init(stateDirectory: URL, maxConcurrent: Int = 3, globalBytesPerSecond: Int64 = 0) throws {
    guard maxConcurrent > 0, globalBytesPerSecond >= 0 else {
      throw DownloadError("Invalid global limits.")
    }
    self.root = stateDirectory
    journal = try Journal(root: stateDirectory)
    self.maxConcurrent = maxConcurrent
    global = Budget(globalBytesPerSecond)
  }
  private func gate(_ source: Source) -> HostGate {
    let key = source.url.host?.lowercased() ?? ""
    if let existing = gates[key] { return existing }
    let host = HostGate()
    gates[key] = host
    return host
  }
  public func metadata(for source: Source, retries: Int = 4) async throws -> Metadata {
    try await inspect(source, retries: retries, gate: gate(source))
  }
  public func download(
    _ source: Source, to destination: URL, options: Options = Options(),
    progress: @escaping ProgressSink = { _ in }
  ) async throws {
    guard destination.isFileURL, (1...16).contains(options.connections),
      (0...10).contains(options.retries), options.bytesPerSecond >= 0
    else {
      throw DownloadError("Invalid destination or transfer options.")
    }
    if let hash = options.checksum {
      guard [32, 64].contains(hash.count), hash.allSatisfy({ $0.isHexDigit }),
        hash == hash.lowercased()
      else {
        throw DownloadError("Expected a lowercase SHA-256 or MD5 digest.")
      }
    }
    if active >= maxConcurrent {
      await withCheckedContinuation { waiting.append($0) }
    } else {
      active += 1
    }
    defer {
      if waiting.isEmpty { active -= 1 } else { waiting.removeFirst().resume() }
    }
    try Task.checkCancellation()
    progress(ProgressEvent(phase: .connecting, bytes: 0, total: nil, bytesPerSecond: 0))
    let host = gate(source)
    let meta = try await inspect(source, retries: options.retries, gate: host)
    try Task.checkCancellation()
    let folder = destination.deletingLastPathComponent()
    let previous = try journal.get(fingerprint(destination.standardizedFileURL.path))
    let credit = options.restart ? 0 : previous?.bytes ?? 0
    try checkSpace(folder, meta.length.map { max(0, $0 - credit) })
    let output = try Output(to: destination, root: root, journal: journal)
    let record = try output.prepare(meta, options)
    let power = options.keepAwake ? gb_awake() : 0
    defer { gb_release(power) }
    let ledger = Ledger(
      record, output: output, global: global, local: Budget(options.bytesPerSecond),
      progress: progress)
    progress(
      ProgressEvent(phase: .downloading, bytes: record.bytes, total: meta.length, bytesPerSecond: 0)
    )
    let worker = Worker(
      source: source, meta: meta, ledger: ledger, retries: options.retries, gate: host)
    do {
      try await withThrowingTaskGroup(of: Void.self) { group in
        for _ in 0..<(meta.resumable ? options.connections : 1) {
          group.addTask { try await worker.run() }
        }
        while try await group.next() != nil {}
      }
      try Task.checkCancellation()
    } catch {
      let saved = try ledger.flush()
      progress(
        ProgressEvent(phase: .paused, bytes: saved.bytes, total: saved.length, bytesPerSecond: 0))
      throw error
    }
    let final = try ledger.flush()
    progress(
      ProgressEvent(phase: .verifying, bytes: final.bytes, total: final.length, bytesPerSecond: 0))
    try output.publish(final)
    progress(
      ProgressEvent(phase: .complete, bytes: final.bytes, total: final.length, bytesPerSecond: 0))
  }
}

extension DownloadEngine {
  /// Read only committed offsets. Sparse-file length cannot be used to infer progress.
  public func checkpointBytes(for destination: URL) throws -> Int64? {
    let key = fingerprint(destination.standardizedFileURL.path)
    return try journal.get(key)?.bytes
  }

  #if os(macOS)
    /// Hold the same exclusive lease used by writers until the partial has been trashed.
    public func trashPartial(for destination: URL) throws {
      let key = fingerprint(destination.standardizedFileURL.path)
      guard let record = try journal.get(key) else {
        throw DownloadError("No matching partial in the download journal.")
      }
      let output = try Output(to: destination, root: root, journal: journal)
      guard record.fileID == output.fileID else {
        throw DownloadError("The partial changed. It was preserved.")
      }
      try FileManager.default.trashItem(
        at: URL(fileURLWithPath: output.partial), resultingItemURL: nil)
      try journal.remove(key)
    }
  #endif
}
