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
    XCTAssertEqual(catalog.choices.map(\.label), ["1080p", "SD", "Audio only"])
    XCTAssertEqual(catalog.choices.first?.estimated, 42)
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
  func testPlaylist() throws {
    let j =
      #"{"entries":[{"title":"one","url":"https://example.org/v"},null,{"url":"file:///tmp/foo"}]}"#
    XCTAssertEqual(try Catalog.parse(Data(j.utf8)).entries.count, 1)
  }
}
