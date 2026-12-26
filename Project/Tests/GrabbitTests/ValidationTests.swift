import Foundation
import XCTest

@testable import GrabbitEngine

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif
final class ValidationTests: XCTestCase {
  func testSources() throws {
    for url in ["data:x", "ftp://example.com/x", "file:///tmp/x", "https://a:b@example.org"] {
      XCTAssertThrowsError(try Source(url))
    }
    var source = try Source("https://example.com/download?token=abc")
    source.cookie = "fake\r\nInjected: yes"
    XCTAssertThrowsError(try source.request(range: nil, validator: nil))
  }
  func testNames() {
    XCTAssertEqual(safeName(".."), "download.bin")
    XCTAssertFalse(safeName("../a:b\\c").contains("/"))
    XCTAssertLessThanOrEqual(safeName(String(repeating: "ক", count: 100)).utf8.count, 200)
  }
  func testValidators() throws {
    func response(_ fields: [String: String]) throws -> HTTPURLResponse {
      try XCTUnwrap(
        HTTPURLResponse(
          url: URL(string: "https://example.org")!, statusCode: 206,
          httpVersion: "HTTP/1.1", headerFields: fields))
    }
    let range = ["Content-Range": "bytes 0-0/1234"]
    XCTAssertFalse(try response(range).metadata().resumable)
    XCTAssertNil(try response(["ETag": "W/\"a\""]).strongValidator)
    XCTAssertNotNil(try response(["ETag": "\"a\""]).strongValidator)
    XCTAssertEqual(try response(range).metadata().length, 1234)
    XCTAssertThrowsError(try response(["Content-Range": "bytes 1-2/5"]).metadata())
  }
  func testID() {
    XCTAssertEqual(
      fingerprint("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
  }
}

final class CheckpointTests: XCTestCase {
  private func record(_ ranges: [Span]) -> Record {
    Record(
      identity: "test", validator: "\"v1\"", length: 12, ranged: true, expected: nil, spans: ranges,
      fileID: "a")
  }
  func testGap() {
    let invalid = record([Span(start: 0, cursor: 3, end: 4), Span(start: 5, cursor: 5, end: 12)])
    XCTAssertThrowsError(try invalid.validate(size: 12))
  }
  func testOverlap() {
    let invalid = record([Span(start: 0, cursor: 7, end: 8), Span(start: 7, cursor: 7, end: 12)])
    XCTAssertThrowsError(try invalid.validate(size: 12))
  }
  func testTruncatedFile() {
    XCTAssertThrowsError(try record([Span(start: 0, cursor: 8, end: 12)]).validate(size: 7))
  }
  func testSplitProgress() throws {
    let valid = record([
      Span(start: 0, cursor: 2, end: 4), Span(start: 8, cursor: 11, end: 12),
      Span(start: 4, cursor: 4, end: 8),
    ])
    try valid.validate(size: 11)
    XCTAssertEqual(valid.bytes, 5)
  }
  func testRetryAfter() {
    XCTAssertEqual(retryDelay("12"), 12)
    XCTAssertEqual(retryDelay("-4"), 0)
    XCTAssertEqual(retryDelay("malformed"), 0)
  }
}
