import Foundation
import GrabbitEngine
import XCTest

@testable import GrabbitDesk

private final class LocalVault: LinkVault, @unchecked Sendable {
  private let lock = NSLock()
  private var links: [UUID: Source] = [:]
  func save(_ source: Source, id: UUID) { lock.withLock { links[id] = source } }
  func load(_ id: UUID) throws -> Source {
    guard let value = lock.withLock({ links[id] }) else { throw DownloadError("Link not found.") }
    return value
  }
  func remove(_ id: UUID) { lock.withLock { links[id] = nil } }
}
@MainActor final class DeskFlow: XCTestCase {
  func waitUntil(_ condition: () -> Bool) async throws {
    let end = ContinuousClock.now.advanced(by: .seconds(20))
    while !condition() {
      if ContinuousClock.now > end { throw DownloadError("Timed out waiting for transfer state.") }
      try await Task.sleep(for: .milliseconds(30))
    }
  }
  func testLiveWorkflow() async throws {
    guard let server = ProcessInfo.processInfo.environment["GRABBIT_FIXTURE"],
      server.hasPrefix("http://127.0.0.1:")
    else {
      throw XCTSkip("Use Verify.command for the loopback test.")
    }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let vault = LocalVault()
    let desk = try Desk(root: root, vault: vault, maximum: 1)
    let link = server + "/slow?token=should-not-be-in-history"
    let dest = root.appendingPathComponent("Archive.zip")
    let m = try await desk.inspect(link)
    let digest = "3aed0fdb9c9551a90256573f8285a43a7d4bc847a2df368411d75dcc4c31c4a0"
    try desk.add(link, metadata: m, destination: dest, connections: 1, checksum: digest)
    let id = try XCTUnwrap(desk.items.first?.id)
    XCTAssertThrowsError(try desk.add(link, metadata: m, destination: dest))
    try desk.add(link, metadata: m, destination: root.appendingPathComponent("Other.pdf"))
    XCTAssertEqual(desk.items.first?.stage, .queued)
    desk.pause(desk.selected)
    try await waitUntil { desk.items.last?.bytes ?? 0 > 0 }
    XCTAssertNotNil(desk.items.last?.eta)
    await desk.shutdown()
    XCTAssertTrue(desk.items.allSatisfy { $0.stage == .paused })
    let reopened = try Desk(root: root, vault: vault)
    await reopened.reconcile()
    XCTAssertGreaterThan(reopened.items.last?.bytes ?? 0, 0)
    reopened.filter(.archive)
    reopened.selectAll()
    XCTAssertEqual(reopened.selected, [id])
    reopened.resume(reopened.selected)
    try await waitUntil { !reopened.active }
    XCTAssertEqual(reopened.items.last?.stage, .complete, reopened.items.last?.error ?? "")
    XCTAssertNil(reopened.items.last?.eta)
    XCTAssertNotNil(reopened.items.last?.identity)
    XCTAssertThrowsError(try vault.load(id))
    XCTAssertEqual(reopened.counts[.finished], 1)
    XCTAssertEqual(reopened.counts[.unfinished], 1)
    reopened.filter(.all)
    reopened.search = "ARCHI"
    XCTAssertEqual(reopened.visible.map(\.id), [id])
    let data = try Data(contentsOf: root.appendingPathComponent("history.sqlite"))
    XCTAssertNil(data.range(of: Data("should-not-be-in-history".utf8)))
    try await reopened.remove([id], trash: false)
    XCTAssertTrue(FileManager.default.fileExists(atPath: dest.path))
    XCTAssertEqual(try Desk(root: root, vault: vault).items.count, 1)
  }
  func testFailureAndRetry() async throws {
    guard let host = ProcessInfo.processInfo.environment["GRABBIT_FIXTURE"],
      host.hasPrefix("http://127.0.0.1:")
    else { throw XCTSkip("Start the local server.") }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let desk = try Desk(root: root, vault: LocalVault())
    let url = host + "/ok"
    let meta = try await desk.inspect(url)
    let file = root.appendingPathComponent("test.bin")
    try desk.add(host + "/login", metadata: meta, destination: file)
    try await waitUntil { !desk.active }
    XCTAssertEqual(desk.items.first?.stage, .failed)
    XCTAssertTrue(desk.items.first?.error?.contains("403") == true)
    guard let id = desk.items.first?.id else { return XCTFail() }
    try desk.replaceLink(id, link: url, digest: nil)
    try await waitUntil { !desk.active }
    XCTAssertEqual(desk.items.first?.stage, .complete)
  }
}

extension DeskFlow {
  func testScheduleAndManualHold() async throws {
    guard let host = ProcessInfo.processInfo.environment["GRABBIT_FIXTURE"] else { throw XCTSkip() }
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let vault = LocalVault()
    let desk = try Desk(root: dir, vault: vault)
    desk.startLane = .timed
    let url = host + "/ok"
    let m = try await desk.inspect(url)
    try desk.add(url, metadata: m, destination: dir.appendingPathComponent("night.bin"))
    desk.tick()
    XCTAssertEqual(desk.items[0].stage, .paused)
    desk.pause(desk.selected)
    desk.plan.enabled = true
    desk.plan.end = 0
    desk.tick()
    XCTAssertEqual(desk.items[0].stage, .paused)
    desk.assign(desk.selected, lane: .timed)
    try await waitUntil { !desk.active }
    XCTAssertEqual(desk.items.first?.stage, .complete)
    let loaded = try Desk(root: dir, vault: vault)
    XCTAssertEqual(loaded.items[0].lane, .timed)
  }
  func testOvernight() async throws {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!
    var plan = WindowPlan()
    plan.enabled = true
    plan.days = [6]
    plan.begin = 1380
    plan.end = 120
    func at(_ date: String) -> Bool {
      plan.permits(ISO8601DateFormatter().date(from: date)!, calendar: cal)
    }
    XCTAssertTrue(at("2026-12-25T23:00:00Z"))
    XCTAssertTrue(at("2026-12-26T01:59:00Z"))
    XCTAssertFalse(at("2026-12-26T02:00:00Z"))
    XCTAssertFalse(at("2026-12-26T23:00:00Z"))
  }
  func testCleaner() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let items = try ["abcd", "abcd", "abce", "temp"].enumerated().map { i, text in
      var item = Item(file: root.appendingPathComponent(String(i)), mime: "text/plain", total: 4)
      item.stage = i == 3 ? .paused : .complete
      let url = i == 3 ? item.part : item.file
      try Data(text.utf8).write(to: url)
      item.identity = fileIdentity(url)
      return item
    }
    let found = Cleaner.scan(items)
    XCTAssertEqual(found.count, 2)
    XCTAssertTrue(found.contains { $0.reason == "Incomplete" })
    XCTAssertTrue(found.contains { $0.reason.contains("SHA-256") })
  }
}

extension DeskFlow {
  func testOneListForTorrentsAndFiles() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let history = try History(root)
    let file = Item(file: root.appendingPathComponent("Course.pdf"), mime: "application/pdf", total: 400)
    try history.put(file)
    let desk = try Desk(root: root, vault: LocalVault())
    let id = UUID()
    let raw = """
    {"id":"\(id)","folder":"\(root.absoluteString)","name":"Sample Linux","category":"","tags":[],"done":2500000,"total":10000000,"upload":0,"download":0,"completed":false,"sourceDigest":"","added":100}
    """
    let job = Swarm(record: try JSONDecoder().decode(TorrentRecord.self, from: Data(raw.utf8)))
    desk.swarms = [job]
    job.state = "Downloading"
    job.active = true
    XCTAssertEqual(desk.counts[.all], 2)
    XCTAssertEqual(desk.visible.count, 2)
    desk.selectAll()
    XCTAssertEqual(desk.selected, [file.id, id])
    XCTAssertEqual(desk.chosen.map(\.id), [file.id])
    desk.search = "linux"
    XCTAssertEqual(desk.visible.first?.transferLabel, "25% · 2.50 / 10.00 MB")
    XCTAssertEqual(desk.selected, [id])
    job.done = job.total
    job.state = "Seeding"
    desk.filter(.finished)
    XCTAssertEqual(desk.visible.map(\.id), [id])
    desk.filter(.unfinished)
    XCTAssertEqual(desk.visible.map(\.id), [file.id])
    desk.filter(.all)
    desk.order = .size
    XCTAssertEqual(desk.visible.map(\.id), [file.id, id])
    XCTAssertEqual(try history.read().count, 1)
  }
}
