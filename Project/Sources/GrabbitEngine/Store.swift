import Foundation
import GRDB
import GrabbitSystem

#if os(macOS)
  import Darwin
#else
  import Glibc
#endif

struct Span: Codable, Sendable {
  let start: Int64
  var cursor: Int64
  var end: Int64
  var remaining: Int64 { end - cursor }
}
struct Record: Codable, Sendable {
  var identity: String
  var validator: String?
  var length: Int64?
  var ranged: Bool
  var expected: String?
  var spans: [Span]
  var fileID: String
  var phase = "partial"
  var bytes: Int64 { spans.reduce(0) { $0 + ($1.cursor - $1.start) } }
  func validate(size: Int64) throws {
    var previous: Int64 = 0
    for part in spans.sorted(by: { $0.start < $1.start }) {
      guard part.start == previous, part.cursor >= part.start, part.cursor <= part.end,
        part.cursor == part.start || part.cursor <= size
      else {
        throw DownloadError("Invalid checkpoint or truncated file. Use --restart to start fresh.")
      }
      previous = part.end
    }
    guard !spans.isEmpty, previous == (length ?? Int64.max), size <= previous else {
      throw DownloadError("Checkpoint size mismatch.")
    }
  }
}
final class Journal: Sendable {
  let db: DatabaseQueue
  init(root: URL) throws {
    try FileManager.default.createDirectory(
      at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    var config = Configuration()
    config.busyMode = .timeout(5)
    config.prepareDatabase { db in try db.execute(sql: "PRAGMA synchronous = FULL") }
    db = try DatabaseQueue(
      path: root.appendingPathComponent("grabbit.sqlite").path, configuration: config)
    var migrator = DatabaseMigrator()
    migrator.registerMigration("v1") { db in
      try db.execute(sql: "CREATE TABLE jobs (id TEXT PRIMARY KEY, state BLOB NOT NULL)")
    }
    try migrator.migrate(db)
  }
  func get(_ id: String) throws -> Record? {
    try db.read { db in
      guard
        let data = try Data.fetchOne(db, sql: "SELECT state FROM jobs WHERE id=?", arguments: [id])
      else { return nil }
      return try JSONDecoder().decode(Record.self, from: data)
    }
  }
  func put(_ id: String, _ record: Record) throws {
    let data = try JSONEncoder().encode(record)
    try db.write { db in
      try db.execute(
        sql: "INSERT OR REPLACE INTO jobs (id,state) VALUES (?,?)", arguments: [id, data])
    }
  }
  func remove(_ id: String) throws {
    try db.write { db in try db.execute(sql: "DELETE FROM jobs WHERE id=?", arguments: [id]) }
  }
}
func fileStatus(_ fd: Int32) throws -> (id: String, size: Int64) {
  var info = stat()
  guard fstat(fd, &info) == 0, (info.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
    info.st_nlink == 1, info.st_uid == geteuid()
  else { throw DownloadError("Invalid partial file.") }
  return ("\(info.st_dev):\(info.st_ino)", Int64(info.st_size))
}
func checkSpace(_ folder: URL, _ needed: Int64?) throws {
  if let amount = try FileManager.default.attributesOfFileSystem(forPath: folder.path)[
    .systemFreeSize] as? NSNumber,
    amount.int64Value < (needed ?? 1)
  {
    throw DownloadError("Insufficient disk space. Free space and resume.")
  }
}
final class Output: Sendable {
  let fd: Int32
  let path: String
  let partial: String
  let id: String
  let journal: Journal
  let fileID: String
  private let lease: Int32
  init(to: URL, root: URL, journal: Journal) throws {
    self.journal = journal
    path = to.standardizedFileURL.path
    partial = path + ".grabbit"
    id = fingerprint(path)
    let leaseFD = open(
      root.appendingPathComponent(id + ".lock").path, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC,
      0o600)
    guard leaseFD >= 0 else { throw DownloadError("Cannot create download lock.") }
    lease = leaseFD
    var handle: Int32 = -1
    do {
      guard flock(leaseFD, LOCK_EX | LOCK_NB) == 0 else {
        throw DownloadError("Download already active.")
      }
      var info = stat()
      if lstat(path, &info) == 0 {
        if let rec = try journal.get(id), rec.phase == "publishing",
          rec.fileID == "\(info.st_dev):\(info.st_ino)"
        {
          try journal.remove(id)
          throw DownloadError("Previous transfer already completed. File preserved.")
        }
        throw DownloadError("Destination exists. Choose another filename.")
      }
      let old = try journal.get(id)
      handle = open(
        partial, O_RDWR | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK | (old == nil ? O_CREAT | O_EXCL : 0),
        0o600)
      guard handle >= 0 else {
        throw DownloadError(
          "Cannot open partial. Check permissions, existing files and download folder.")
      }
      guard flock(handle, LOCK_EX | LOCK_NB) == 0 else { throw DownloadError("Partial is busy.") }
      let status = try fileStatus(handle)
      guard old == nil || old?.fileID == status.id else {
        throw DownloadError("Partial file replaced. Choose a different output.")
      }
      fd = handle
      fileID = status.id
    } catch {
      if handle >= 0 { close(handle) }
      close(leaseFD)
      throw error
    }
  }
  deinit {
    close(fd)
    close(lease)
  }
  func prepare(_ meta: Metadata, _ options: Options) throws -> Record {
    if var old = try journal.get(id), !options.restart {
      try old.validate(size: fileStatus(fd).size)
      let changed = DownloadError(
        "Source changed or cannot resume safely. Partial preserved. Confirm with --restart or choose a new destination."
      )
      guard old.ranged, meta.resumable, old.length == meta.length, old.validator == meta.validator
      else { throw changed }
      if let expected = options.checksum {
        guard old.expected == nil || old.expected == expected else { throw changed }
        old.expected = expected
      }
      if old.identity != meta.identity {
        guard options.refresh, old.expected?.count == 64 else {
          throw DownloadError(
            "New URL. Supply --refresh and trusted SHA-256, or use --restart. Partial preserved.")
        }
        old.identity = meta.identity
      }
      try journal.put(id, old)
      return old
    }
    var spans: [Span] = []
    let length = meta.length ?? Int64.max
    let count = meta.resumable ? min(options.connections, max(1, Int(length / 65536))) : 1
    for i in 0..<count {
      let start = length / Int64(count) * Int64(i)
      spans.append(
        Span(
          start: start, cursor: start, end: i == count - 1 ? length : start + length / Int64(count))
      )
    }
    let record = Record(
      identity: meta.identity, validator: meta.validator, length: meta.length,
      ranged: meta.resumable,
      expected: options.checksum, spans: spans, fileID: fileID)
    try journal.put(id, record)
    guard ftruncate(fd, 0) == 0 else { throw DownloadError("Cannot reset partial file.") }
    return record
  }
  func checkpoint(_ record: Record) throws {
    guard fsync(fd) == 0 else { throw DownloadError("Disk flush failed. Check free space.") }
    try journal.put(id, record)
  }
  func publish(_ record: Record) throws {
    let status = try fileStatus(fd)
    try record.validate(size: status.size)
    guard record.bytes == status.size, record.length == nil || status.size == record.length else {
      throw DownloadError("File incomplete. Partial preserved.")
    }
    if let expected = record.expected {
      var bytes = [UInt8](repeating: 0, count: expected.count / 2)
      guard gb_digest(fd, expected.count == 32 ? 1 : 0, &bytes) == 1, hex(bytes) == expected else {
        throw DownloadError(
          "Checksum mismatch. Partial preserved. Confirm --restart to download again.")
      }
    }
    try Task.checkCancellation()
    guard gb_quarantine(fd) == 0 else {
      throw DownloadError("macOS could not quarantine the file. Partial preserved.")
    }
    var ready = record
    ready.phase = "publishing"
    try checkpoint(ready)
    var info = stat()
    guard lstat(partial, &info) == 0, "\(info.st_dev):\(info.st_ino)" == fileID,
      gb_publish(partial, path) == 0
    else { throw DownloadError("Cannot publish file. Check for a name conflict.") }
    try journal.remove(id)
  }
}
