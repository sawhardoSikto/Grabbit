import Foundation
import GrabbitEngine
import XCTest

@testable import GrabbitMedia

final class CatalogTests: XCTestCase {
  func testRouting() throws {
    for value in [
      "https://www.facebook.com/reel/123456789012", "https://fb.watch/123", "https://youtu.be/abc",
      "https://m.youtube.com/watch?v=42", "https://example.org/movie.mpd",
      "https://www.instagram.com/reel/abc/",
    ] {
      XCTAssertTrue(LinkKind.video(try Source(value).url))
    }
    for value in [
      "https://notfacebook.com/reel/12", "https://example.com/file.zip",
      "https://example.com/file.mp4", "https://facebook.com.example.com/reel/5",
    ] {
      XCTAssertFalse(LinkKind.video(try Source(value).url))
    }
  }
  func testFormats() throws {
    let raw =
      #"{"id":"123","title":"../Example:Title","duration":10,"formats":[{"format_id":"137","ext":"mp4","vcodec":"avc1","acodec":"none","width":1920,"height":1080,"protocol":"https","url":"https://example.com/a","filesize":40},{"format_id":"140","ext":"m4a","vcodec":"none","acodec":"mp4a","protocol":"https","url":"https://example.com/b","filesize":2},{"format_id":"sd","ext":"mp4","protocol":"https","url":"https://example.com/c"},{"format_id":"bad+format","ext":"mp4","protocol":"https","url":"https://example.com/d"}]}"#
    let catalog = try Catalog.parse(Data(raw.utf8))
    XCTAssertEqual(catalog.choices.map(\.label), ["1080p", "SD"])
    XCTAssertEqual(catalog.choices.first?.estimated, 42)
    XCTAssertEqual(catalog.choices.first?.expectedTracks, [40, 2])
    XCTAssertEqual(catalog.choices.first?.requiresAudio, true)
    XCTAssertEqual(catalog.choices.first?.ids, ["137", "140"])
    XCTAssertFalse(catalog.suggestedName.contains("/"))
    XCTAssertFalse(catalog.suggestedName.hasPrefix("."))
  }
  func testRejectRestrictedOrLive() {
    for json in [
      #"{"_has_drm":true}"#, #"{"is_live":true}"#,
      #"{"id":"5","formats":[{"url":"file:///tmp/private","format_id":"2","protocol":"file","ext":"mp4"}]}"#,
    ] {
      XCTAssertThrowsError(try Catalog.parse(Data(json.utf8)))
    }
  }
  func testMP4OnlyAndNoFakeLengths() throws {
    let json =
      #"{"id":"v","duration":123,"formats":[{"format_id":"22","ext":"mp4","protocol":"https","url":"https://example.org/v","height":720,"filesize_approx":99999999,"tbr":2000},{"format_id":"2","ext":"webm","vcodec":"vp8","acodec":"opus","protocol":"https","url":"https://example.org/v2"},{"format_id":"3","ext":"m4a","vcodec":"none","acodec":"aac","protocol":"https","url":"https://example.org/audio"}]}"#
    let choices = try Catalog.parse(Data(json.utf8)).choices
    XCTAssertEqual(choices.map(\.ext), ["mp4"])
    XCTAssertNil(choices.first?.estimated)
  }
  func testPlaylist() throws {
    let j =
      #"{"entries":[{"title":"one","url":"https://example.org/v"},null,{"url":"file:///tmp/foo"}]}"#
    XCTAssertEqual(try Catalog.parse(Data(j.utf8)).entries.count, 1)
  }
}

extension CatalogTests {
  func testPreferOriginalOverHigherBitrateDub() throws {
    let raw = """
      {"id":"clip","formats":[
      {"format_id":"137","ext":"mp4","vcodec":"avc1","acodec":"none","height":1080,"url":"https://example.com/v","protocol":"https","filesize":960},
      {"format_id":"140-1","ext":"m4a","vcodec":"none","acodec":"mp4a","url":"https://example.com/en","protocol":"https","filesize":45,"format_note":"English dubbed default","language":"en","tbr":200},
      {"format_id":"140-2","ext":"m4a","vcodec":"none","acodec":"mp4a","url":"https://example.com/bn","protocol":"https","filesize":40,"format_note":"Bengali original","language":"bn","tbr":100}]}
      """
    let items = try Catalog.parse(Data(raw.utf8)).choices
    XCTAssertEqual(items.map(\.audio), ["140-2", "140-1"])
    XCTAssertEqual(items.first?.language, "bn")
    XCTAssertEqual(items.first?.audioRole, "Original")
    XCTAssertEqual(items.first?.estimated, 1000)
    XCTAssertEqual(items.last?.estimated, 1005)
    XCTAssertNotEqual(items.first?.audioKey, items.last?.audioKey)
  }
  func testOverlapAndRetryCounters() {
    final class Log: @unchecked Sendable { var events: [ProgressEvent] = [] }
    let log = Log()
    let meter = TrackProgress(lengths: [960, 40]) { log.events.append($0) }
    meter.update(0, bytes: 950)
    meter.update(1, bytes: 10)
    meter.update(0, bytes: 960, done: true)
    meter.update(1, bytes: 5)
    meter.update(1, bytes: 40, done: true)
    XCTAssertEqual(log.events.map(\.bytes), [950, 960, 970, 970, 1000])
    XCTAssertTrue(log.events.allSatisfy { $0.total == 1000 })
    XCTAssertEqual(log.events[2].detail, "Finishing audio")
  }
}
