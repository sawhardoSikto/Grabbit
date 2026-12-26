import Foundation
import GrabbitEngine
import XCTest

@testable import GrabbitMedia

@MainActor final class MetadataOnly: XCTestCase {
  func testOptInPublicMetadata() async throws {
    let env = ProcessInfo.processInfo.environment
    guard let raw = env["GRABBIT_PROBE_URL"], let home = env["GRABBIT_TEST_TOOLS"] else {
      throw XCTSkip("No public video metadata check requested.")
    }
    let source = try Source(raw)
    XCTAssertTrue(LinkKind.video(source.url))
    let engine = VideoEngine(
      testTools: MediaTools(
        folder: URL(fileURLWithPath: home),
        hasDeno: FileManager.default.isExecutableFile(atPath: home + "/deno")))
    let result = try await engine.inspect(source)
    XCTAssertTrue(result.choices.contains { !$0.audioOnly })
    print("Catalog options:", result.choices.map { [$0.label, $0.dimensions, $0.ext, $0.codec] })
  }
}
