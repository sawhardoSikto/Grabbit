import Foundation
import GrabbitEngine
import XCTest

@testable import GrabbitDesk
@testable import GrabbitMedia

@MainActor final class MediaFlow: XCTestCase {
  func testRealTools() async throws {
    let env = ProcessInfo.processInfo.environment
    guard let url = env["GRABBIT_MEDIA_URL"], url.hasPrefix("http://127.0.0.1:"),
      let home = env["GRABBIT_TEST_TOOLS"]
    else { throw XCTSkip("Run Tests/Integration/video.py with verified tools.") }
    let tools = MediaTools(
      folder: URL(fileURLWithPath: home),
      hasDeno: FileManager.default.isExecutableFile(atPath: home + "/deno"))
    let engine = VideoEngine(testTools: tools)
    let source = try Source(url + "sample.mpd")
    let result = try await engine.inspect(source)
    XCTAssertEqual(result.choices.map(\.label), ["180p"])
    let output = FileManager.default.temporaryDirectory.appendingPathComponent(
      "Video test " + UUID().uuidString)
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: output) }
    for choice in result.choices {
      let file = output.appendingPathComponent("Δ Test." + choice.ext)
      try await engine.download(source, choice: choice, to: file) { _ in }
      let summary = try await tools.run(
        "ffprobe",
        ["-v", "error", "-show_entries", "stream=codec_type", "-of", "csv=p=0", file.path],
        in: output)
      let streams = String(decoding: summary, as: UTF8.self).split(separator: "\n")
      XCTAssertEqual(streams, choice.audioOnly ? ["audio"] : ["video", "audio"])
      do {
        try await engine.download(source, choice: choice, to: file) { _ in }
        XCTFail("Expected output collision to stop publication")
      } catch is DownloadError {}
    }
    let direct = try Source(url + "clip.mp4")
    let clip = try await engine.inspect(direct)
    let format = try XCTUnwrap(clip.choices.first)
    XCTAssertEqual(format.ids.count, 1)
    try await engine.download(
      direct, choice: format, to: output.appendingPathComponent("clip." + format.ext)
    ) { _ in }
    let names = try FileManager.default.contentsOfDirectory(atPath: output.path)
    XCTAssertEqual(names.count, 2)
  }
}

private final class MediaVault: LinkVault, @unchecked Sendable {
  private let lock = NSLock()
  private var storage = [UUID: Source]()
  func save(_ source: Source, id: UUID) { lock.withLock { storage[id] = source } }
  func load(_ id: UUID) throws -> Source {
    guard let link = lock.withLock({ storage[id] }) else { throw DownloadError("Missing source") }
    return link
  }
  func remove(_ id: UUID) { lock.withLock { storage[id] = nil } }
}
extension MediaFlow {
  func testQueuedVideoAndCancellation() async throws {
    let env = ProcessInfo.processInfo.environment
    guard let url = env["GRABBIT_MEDIA_URL"], url.hasPrefix("http://127.0.0.1:"),
      let home = env["GRABBIT_TEST_TOOLS"]
    else { throw XCTSkip("Start the media test server.") }
    let tools = MediaTools(
      folder: URL(fileURLWithPath: home),
      hasDeno: FileManager.default.isExecutableFile(atPath: home + "/deno"))
    let video = VideoEngine(testTools: tools)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let vault = MediaVault()
    let desk = try Desk(root: root, vault: vault, video: video)
    let link = url + "sample.mpd"
    let catalog = try await desk.inspectVideo(link)
    let choice = try XCTUnwrap(catalog.choices.first)
    let file = root.appendingPathComponent("Preview." + choice.ext)
    try desk.addMedia(link, choice: choice, destination: file)
    let id = try XCTUnwrap(desk.items.first?.id)
    try await Task.sleep(for: .milliseconds(80))
    desk.pause([id])
    try await wait(desk)
    XCTAssertEqual(desk.items.first?.stage, .paused)
    XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    desk.resume([id])
    try await wait(desk)
    XCTAssertEqual(desk.items.first?.stage, .complete, desk.items.first?.error ?? "")
    XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    XCTAssertThrowsError(try vault.load(id))
    let reopened = try Desk(root: root, vault: vault, video: video)
    XCTAssertEqual(reopened.items.first?.media, choice)
    let actual = try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber
    XCTAssertEqual(reopened.items.first?.total, actual?.int64Value)
    XCTAssertEqual(reopened.items.first?.bytes, actual?.int64Value)
    XCTAssertEqual(reopened.items.first?.stage, .complete)
    XCTAssertTrue(
      try FileManager.default.contentsOfDirectory(atPath: root.path).allSatisfy {
        !$0.hasPrefix(".grabbit-media-")
      })
  }
  private func wait(_ model: Desk) async throws {
    let end = ContinuousClock.now.advanced(by: .seconds(100))
    while model.active {
      guard ContinuousClock.now < end else { throw DownloadError("Timed out waiting for queue.") }
      try await Task.sleep(for: .milliseconds(40))
    }
  }
}
