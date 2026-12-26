import Foundation
import XCTest

@testable import GrabbitDesk

final class TorrentBoardTests: XCTestCase {
  private func sample(_ value: Int) -> TorrentRow {
    TorrentRow(
      id: UUID(), name: "Archive \(value)", state: value == 2 ? "Checking" : "Downloading",
      category: "Tools", tags: ["Work"], trackers: ["example.org"],
      down: value, up: value, peers: value, seeds: value, done: Int64(value * value),
      total: Int64(value * 12), running: true, failed: false, loading: false, stalled: false)
  }
  func testColumnOrderingAndStableTies() {
    let small = sample(2)
    let big = sample(10)
    let tie = sample(2)
    XCTAssertEqual(TorrentColumn.allCases.count, 9)
    for field in TorrentColumn.allCases {
      let input = [big, small, tie]
      let first = field == .eta ? [big, small, tie] : [small, tie, big]
      let reverse = field == .eta ? [small, tie, big] : [big, small, tie]
      XCTAssertEqual(field.sorted(input, ascending: true), first, field.rawValue)
      XCTAssertEqual(field.sorted(input, ascending: false), reverse, field.rawValue)
    }
  }
  func testSidebarAndSearch() {
    let row = sample(10)
    XCTAssertTrue(TorrentFilter.downloading.matches(row))
    XCTAssertTrue(TorrentFilter.active.matches(row))
    XCTAssertFalse(TorrentFilter.stopped.matches(row))
    XCTAssertTrue(row.matches("WORK", by: .tag))
    XCTAssertTrue(row.matches("  tools ", by: .category))
    XCTAssertTrue(row.matches("EXAMPLE", by: .tracker))
    XCTAssertFalse(row.matches("paused", by: .status))
  }
}
