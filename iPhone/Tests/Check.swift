import Foundation

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif
@main struct TestPhone {
  static func main() throws {
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: tmp) }
    let source = URL(string: "https://example.org/movie.mp4")!
    func response(_ type: String, _ bytes: Int? = nil) -> HTTPURLResponse {
      var headers = ["Content-Type": type]
      if let bytes { headers["Content-Length"] = String(bytes) }
      return HTTPURLResponse(url: source, statusCode: 200, httpVersion: nil, headerFields: headers)!
    }
    try Data("<!DOCTYPE html><html>link".utf8).write(to: tmp)
    precondition((try? Files.name(tmp, response: response("video/mp4"), videoOnly: true)) == nil)
    try FileManager.default.removeItem(at: tmp)
    try FileManager.default.copyItem(at: URL(fileURLWithPath: "Tests/clip.mp4"), to: tmp)
    let name = try Files.name(tmp, response: response("video/mp4"), videoOnly: true)
    precondition(name.hasSuffix(".mp4"))
    precondition(
      (try? Files.name(tmp, response: response("video/mp4", 9_999_999), videoOnly: true)) == nil)
    precondition((try? Files.checked(URL(string: "http://example.com/a")!)) == nil)
    precondition(Files.mb(1_234_567) == "1.23 MB")
    precondition(
      (try? Files.name(tmp, response: response("audio/mpeg"), videoOnly: false, mp3Only: true))
        == nil)
    let testMP3 = URL(fileURLWithPath: "Tests/Silence.mp3")
    let result = try Files.name(
      testMP3, response: response("audio/mpeg"), videoOnly: false, mp3Only: true)
    precondition(result.hasSuffix(".mp3"))
    let neutral = try Files.name(
      testMP3, response: response("application/octet-stream"), videoOnly: false, mp3Only: true)
    precondition(neutral.hasSuffix(".mp3"))
    try Data("ID3".utf8).write(to: tmp)
    precondition(
      (try? Files.name(tmp, response: response("audio/mpeg"), videoOnly: false, mp3Only: true))
        == nil)
    print("PASS direct MP3, binary MP3, fake ID3, mislabeled MP4")
    print("PASS direct video, disguised HTML, truncated length, HTTPS, MB")
  }
}
