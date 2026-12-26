import Foundation
import XCTest

@testable import GrabbitDesk

final class ItemTests: XCTestCase {
  func testFileKinds() {
    let pairs: [(String, Group)] = [
      ("a.MP4", .video), ("b.zip", .archive), ("a.APK", .apk), ("x.pages", .document),
      ("a.dmg", .program), ("photo.jpeg", .image), ("a.flac", .music),
    ]
    for (name, kind) in pairs {
      XCTAssertEqual(Group.classify(URL(fileURLWithPath: name), mime: ""), kind)
    }
  }
  func testTenThousandRows() {
    let items = (0..<10000).map {
      Item(
        file: URL(fileURLWithPath: "/tmp/file\($0).zip"), mime: "application/zip", total: Int64($0))
    }
    let matches = Item.filtered(
      items, group: .archive, query: "FILE99", field: .size, ascending: false)
    XCTAssertEqual(matches.count, 111)
    XCTAssertEqual(matches.first?.total, 9999)
    XCTAssertEqual(Set(items.map(\.id)).count, 10000)
  }
}
