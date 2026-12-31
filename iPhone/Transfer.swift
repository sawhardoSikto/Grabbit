import Foundation

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

enum FileIssue: LocalizedError {
  case invalid, page, unsupported, incomplete, busy, notMP3
  var errorDescription: String? {
    switch self {
    case .invalid: return "Enter a direct HTTPS link without a username or password."
    case .notMP3:
      return "This is not an MP3 file. Paste the direct MP3 link supplied by the publisher."
    case .page:
      return "This is a webpage or a private link. Use a direct file link, such as MP3 or MP4."
    case .unsupported: return "Share an MP4 video. This source is not a compatible MP4."
    case .incomplete: return "The transfer was incomplete. Try again."
    case .busy: return "A transfer is already running. Wait for it to finish."
    }
  }
}
enum Files {
  static func checked(_ url: URL) throws -> URL {
    guard url.scheme?.lowercased() == "https", url.host?.isEmpty == false, url.user == nil,
      url.password == nil
    else { throw FileIssue.invalid }
    return url
  }
  static func mb(_ count: Int64) -> String { String(format: "%.2f MB", Double(count) / 1_000_000) }
  // Check MPEG Audio Layer III frames. A file extension, MIME type or ID3 tag alone isn't enough.
  static func validMP3(_ file: URL) throws -> Bool {
    let f = try FileHandle(forReadingFrom: file)
    defer { try? f.close() }
    let prefix = [UInt8](try f.read(upToCount: 10) ?? Data())
    guard prefix.count == 10 else { return false }
    var offset: UInt64 = 0
    if prefix.prefix(3).elementsEqual("ID3".utf8) {
      guard prefix[6...9].allSatisfy({ $0 < 128 }) else { return false }
      offset = 10 + prefix[6...9].reduce(UInt64(0)) { ($0 << 7) + UInt64($1) }
      if prefix[3] == 4 && prefix[5] & 0x10 != 0 { offset += 10 }
    }
    try f.seek(toOffset: offset)
    let data = [UInt8](try f.read(upToCount: 16384) ?? Data())
    func frame(_ i: Int) -> Int? {
      guard i + 4 <= data.count, data[i] == 0xff, data[i + 1] & 0xe6 == 0xe2 else { return nil }
      let version = Int(data[i + 1] >> 3) & 3
      let rateIndex = Int(data[i + 2] >> 2) & 3
      let code = Int(data[i + 2] >> 4)
      guard version != 1, rateIndex < 3, (1...14).contains(code) else { return nil }
      let rates =
        version == 3
        ? [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320]
        : [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160]
      let hz = [44100, 48000, 32000][rateIndex] / (version == 3 ? 1 : (version == 2 ? 2 : 4))
      let bytes = (version == 3 ? 144000 : 72000) * rates[code] / hz + Int((data[i + 2] >> 1) & 1)
      return i + bytes <= data.count ? i + bytes : nil
    }
    for start in 0..<min(1024, data.count) {
      if let next = frame(start), frame(next) != nil { return true }
    }
    return false
  }
  static func name(_ file: URL, response: HTTPURLResponse, videoOnly: Bool, mp3Only: Bool = false)
    throws -> String
  {
    guard response.statusCode == 200, let url = response.url else { throw FileIssue.page }
    _ = try checked(url)
    let attr = try FileManager.default.attributesOfItem(atPath: file.path)
    guard let n = (attr[.size] as? NSNumber)?.int64Value, n > 0,
      response.expectedContentLength <= 0
        || response.value(forHTTPHeaderField: "Content-Encoding") != nil
        || n == response.expectedContentLength
    else { throw FileIssue.incomplete }
    let handle = try FileHandle(forReadingFrom: file)
    defer { try? handle.close() }
    let header = try handle.read(upToCount: 1024) ?? Data()
    let sample = String(decoding: header, as: UTF8.self).lowercased()
    let mime = response.mimeType?.lowercased() ?? ""
    guard
      !["text/html", "application/xhtml+xml", "application/json", "application/dash+xml"].contains(
        mime),
      !mime.contains("mpegurl"), !sample.contains("<html"), !sample.contains("<!doctype html"),
      !sample.contains("#extm3u"), !sample.contains("<mpd ")
    else { throw FileIssue.page }
    let raw = (response.suggestedFilename ?? url.lastPathComponent) as NSString
    var name = String(raw.lastPathComponent.prefix(100)).components(
      separatedBy:
        CharacterSet.controlCharacters.union(CharacterSet(charactersIn: "/:\\")).union(
          .illegalCharacters)
    )
    .joined(separator: "_").trimmingCharacters(
      in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
    if name.isEmpty { name = "Download" }
    let ext = (name as NSString).pathExtension.lowercased()
    if !videoOnly
      && (mp3Only || ext == "mp3" || url.pathExtension.lowercased() == "mp3"
        || ["audio/mpeg", "audio/mp3", "audio/x-mp3"].contains(mime))
    {
      guard try validMP3(file) else { throw FileIssue.notMP3 }
      return (name as NSString).deletingPathExtension + ".mp3"
    }
    if videoOnly || mime.hasPrefix("video/") || ["mp4", "mov", "webm", "mkv", "m4v"].contains(ext) {
      let brand = String(decoding: header.dropFirst(8).prefix(4), as: UTF8.self)
      guard header.dropFirst(4).prefix(4).elementsEqual("ftyp".utf8),
        ["isom", "mp41", "mp42", "avc1", "dash", "M4V ", "MSNV"].contains(brand)
          || brand.hasPrefix("iso")
      else { throw FileIssue.unsupported }
      name = (name as NSString).deletingPathExtension + ".mp4"
    }
    return name
  }
  static func unused(_ name: String, in folder: URL) -> URL {
    let original = folder.appendingPathComponent(name)
    var result = original
    var index = 1
    while FileManager.default.fileExists(atPath: result.path) {
      result = folder.appendingPathComponent(
        (name as NSString).deletingPathExtension + " (\(index))")
      if !original.pathExtension.isEmpty { result.appendPathExtension(original.pathExtension) }
      index += 1
    }
    return result
  }
}
final class Transfer: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
  let folder: URL
  let videoOnly: Bool
  let mp3Only: Bool
  let report: (Int64, Int64) -> Void
  let finish: (Result<URL, Error>) -> Void
  private var saved: Result<URL, Error>?
  init(
    folder: URL, videoOnly: Bool, mp3Only: Bool = false, report: @escaping (Int64, Int64) -> Void,
    finish: @escaping (Result<URL, Error>) -> Void
  ) {
    self.folder = folder
    self.videoOnly = videoOnly
    self.mp3Only = mp3Only
    self.report = report
    self.finish = finish
  }
  func start(_ url: URL) throws -> URLSessionDownloadTask {
    let valid = try Files.checked(url)
    let session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: nil)
    let task = session.downloadTask(with: valid)
    task.resume()
    session.finishTasksAndInvalidate()
    return task
  }
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
  ) {
    guard let url = request.url, (try? Files.checked(url)) != nil else {
      completionHandler(nil)
      return
    }
    completionHandler(request)
  }
  func urlSession(
    _ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
  ) { report(totalBytesWritten, totalBytesExpectedToWrite) }
  func urlSession(
    _ session: URLSession, downloadTask: URLSessionDownloadTask,
    didFinishDownloadingTo location: URL
  ) {
    saved = Result {
      guard let response = downloadTask.response as? HTTPURLResponse else {
        throw FileIssue.invalid
      }
      let name = try Files.name(
        location, response: response, videoOnly: videoOnly, mp3Only: mp3Only)
      let target = Files.unused(name, in: folder)
      try FileManager.default.moveItem(at: location, to: target)
      return target
    }
  }
  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    finish(saved ?? .failure(error ?? FileIssue.incomplete))
  }
}
