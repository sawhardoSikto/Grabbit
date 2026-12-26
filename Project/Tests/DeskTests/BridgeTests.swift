import Foundation
import XCTest

@testable import GrabbitDesk

@MainActor final class BridgeTests: XCTestCase {
  func testSwarmStdio() async throws {
    let fm = FileManager.default
    let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: dir) }
    let script = dir.appendingPathComponent("test.py")
    let python = ProcessInfo.processInfo.environment["GRABBIT_TEST_PYTHON"] ?? "/usr/bin/python3"
    let code = """
      import sys,json
      request=json.loads(sys.stdin.readline())
      assert request['source']=='test input'
      print(json.dumps(dict(title='Test',state='Choose files',files=[dict(id=0,name='a',size=5),dict(id=1,name='b',size=9)])),flush=True)
      command=json.loads(sys.stdin.readline())
      assert command['op']=='start' and command['ids']==[0]
      print(json.dumps(dict(state='Downloading',peers=3,seeds=1,total=5,done=3)),flush=True)
      assert json.loads(sys.stdin.readline())['op']=='pause'
      print(json.dumps(dict(state='Paused')),flush=True)
      sys.stdin.read()
      """
    try code.write(to: script, atomically: true, encoding: .utf8)
    let job = try Swarm(
      source: "test input", destination: dir, python: URL(fileURLWithPath: python), script: script)
    defer { job.close() }
    func waitFor(_ state: String) async throws {
      for _ in 0..<200 {
        if job.state == state { return }
        try await Task.sleep(for: .milliseconds(25))
      }
      XCTFail("Bridge did not receive " + state)
    }
    try await waitFor("Choose files")
    XCTAssertEqual(job.selected, [0, 1])
    XCTAssertEqual(job.expected, 14)
    job.setLabels("  Docs  ", tags: "work, test, work")
    XCTAssertEqual(job.tags, ["work", "test"])
    XCTAssertTrue(job.row.matches("doc", by: .category))
    XCTAssertTrue(job.row.matches("WORK", by: .tag))
    XCTAssertTrue(TorrentFilter.ready.matches(job.row))
    XCTAssertFalse(TorrentFilter.error.matches(job.row))
    job.selected = [0]
    job.send("start")
    try await waitFor("Downloading")
    XCTAssertTrue(TorrentFilter.downloading.matches(job.row))
    XCTAssertEqual(job.row.progress, 0.6, accuracy: 0.0001)
    XCTAssertEqual(job.peers, 3)
    XCTAssertEqual(job.seeds, 1)
    job.send("pause")
    try await waitFor("Paused")
    XCTAssertFalse(job.active)
    try fm.createDirectory(at: job.folder, withIntermediateDirectories: true)
    let data = try JSONEncoder().encode(TorrentRecord(job))
    XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("test input"))
    let record = try JSONDecoder().decode(TorrentRecord.self, from: data)
    let reopened = Swarm(record: record)
    XCTAssertTrue(reopened.dormant)
    XCTAssertEqual(reopened.row.total, 5)
    XCTAssertEqual(reopened.row.done, 3)
    XCTAssertEqual(reopened.category, "Docs")
    XCTAssertTrue(TorrentFilter.stopped.matches(reopened.row))
    let again = try Swarm(
      source: "test input", destination: dir, python: URL(fileURLWithPath: python), script: script,
      jobID: job.id, restore: true, previous: record, resumeAfterMetadata: true)
    defer { again.close() }
    for _ in 0..<100 {
      if again.active { break }
      try await Task.sleep(for: .milliseconds(25))
    }
    XCTAssertTrue(again.active)
    XCTAssertEqual(again.selected, [0])
    again.send("pause")
    try fm.removeItem(at: job.folder)
    XCTAssertTrue(TorrentFilter.error.matches(Swarm(record: record).row))
  }
}
