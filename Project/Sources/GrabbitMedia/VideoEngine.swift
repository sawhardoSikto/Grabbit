import Foundation
import GrabbitEngine
import GrabbitSystem

#if os(macOS)
  import Darwin
#else
  import Glibc
#endif

public actor VideoEngine {
  private var tools: MediaTools?
  public init() {}
  init(testTools: MediaTools) { tools = testTools }
  private func verified() throws -> MediaTools {
    if let tools { return tools }
    let found = try MediaTools.installed()
    tools = found
    return found
  }
  private func workspace(_ root: URL) throws -> URL {
    let dir = root.appendingPathComponent(".grabbit-media-" + UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(
      at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    return dir
  }
  private func metadata(_ source: Source, _ dir: URL) async throws -> (Catalog, Data) {
    let tools = try verified()
    let input = Data((source.url.absoluteString + "\n").utf8)
    let json = try await tools.run(
      "yt-dlp",
      tools.base + [
        "--dump-single-json", "--no-check-formats", "--skip-download", "--flat-playlist",
        "--playlist-end", "100", "--batch-file", "-",
      ], in: dir, input: input)
    try Task.checkCancellation()
    return (try Catalog.parse(json), json)
  }
  public func inspect(_ source: Source) async throws -> Catalog {
    let dir = try workspace(FileManager.default.temporaryDirectory)
    defer { try? FileManager.default.removeItem(at: dir) }
    return try await metadata(source, dir).0
  }

  // No stream URLs or cookies in history. Refresh signed stream URLs on every attempt.
  public func download(
    _ source: Source, choice: VideoChoice, to dest: URL, progress: @escaping ProgressSink
  ) async throws {
    let fm = FileManager.default
    guard dest.isFileURL, !fm.fileExists(atPath: dest.path),
      dest.pathExtension.lowercased() == choice.ext
    else {
      throw DownloadError("Check the extension and choose an unused name.")
    }
    let tools = try verified()
    let parent = dest.deletingLastPathComponent()
    let dir = try workspace(parent)
    defer { try? fm.removeItem(at: dir) }
    let power = gb_awake()
    defer { gb_release(power) }
    let (catalog, json) = try await metadata(source, dir)
    guard
      let format = catalog.choices.first(where: {
        $0.mediaID == choice.mediaID && $0.id == choice.id && $0.height == choice.height
          && $0.audioKey == choice.audioKey
      })
    else {
      throw DownloadError(
        "The video or selected format changed. Add the link again to review the available qualities."
      )
    }
    if let original = choice.estimated, let fresh = format.estimated, original != fresh {
      throw DownloadError("The source size changed. Add the link again to review the updated MP4.")
    }
    if let estimate = format.estimated,
      let free = try fm.attributesOfFileSystem(forPath: parent.path)[.systemFreeSize] as? NSNumber,
      free.int64Value < estimate * 2
    {
      throw DownloadError(
        "Insufficient space for the media and merged output. Choose a different folder.")
    }
    let meter = TrackProgress(
      lengths: format.trackSizes ?? format.ids.map { _ in nil }, send: progress)
    let received = try await withThrowingTaskGroup(of: Int64.self) { group in
      for (i, identifier) in format.ids.enumerated() {
        group.addTask {
          try Task.checkCancellation()
          let filename = "stream\(i).bin"
          let args =
            tools.base + [
              "--load-info-json", "-", "--no-simulate", "--no-playlist", "--no-overwrites",
              "--continue", "--fragment-retries", "3",
              "--abort-on-unavailable-fragments", "--downloader", "m3u8:native", "--fixup", "never",
              "--quiet", "--newline", "--progress", "--progress-delta", "0.25",
              "--progress-template",
              "GB|%(progress.downloaded_bytes)s|%(progress.speed)s|%(progress.total_bytes)s",
              "-f", identifier, "--output", filename,
            ]
          meter.update(i, bytes: 0)
          _ = try await tools.run("yt-dlp", args, in: dir, input: json, timeout: 24 * 3600) {
            line in
            let values = line.split(separator: "|")
            guard values.count == 4, values.first == "GB", let count = Int64(values[1]), count >= 0,
              count <= Int64.max / 4
            else { return }
            let speed = Double(values[2]) ?? 0
            meter.update(i, bytes: count, speed: speed, total: Int64(values[3]))
          }
          let bytes = try regularBytes(dir.appendingPathComponent(filename))
          if let tracks = format.expectedTracks, tracks.indices.contains(i),
            let expected = tracks[i],
            expected != bytes
          {
            throw DownloadError(
              "Stream size changed or the transfer was incomplete. Review the link again.")
          }
          meter.update(i, bytes: bytes, done: true)
          return bytes
        }
      }
      var total: Int64 = 0
      for try await n in group { total += n }
      return total
    }
    try Task.checkCancellation()
    progress(ProgressEvent(phase: .merging, bytes: received, total: received, bytesPerSecond: 0))
    let output = "finished." + format.ext
    var args = ["-nostdin", "-hide_banner", "-loglevel", "error", "-xerror", "-n"]
    for i in format.ids.indices { args += ["-protocol_whitelist", "file", "-i", "stream\(i).bin"] }
    if format.audioOnly {
      args += ["-map", "0:a:0"]
    } else {
      args += ["-map", "0:v:0", "-map", format.ids.count == 2 ? "1:a:0" : "0:a:0?"]
    }
    args += ["-c", "copy", "-map_metadata", "-1", "-map_chapters", "-1"]
    args += ["-f", "mp4"]
    args.append(output)
    _ = try await tools.run("ffmpeg", args, in: dir, timeout: 3600)
    progress(ProgressEvent(phase: .verifying, bytes: received, total: received, bytesPerSecond: 0))
    let check = try await tools.run(
      "ffprobe",
      [
        "-v", "error", "-protocol_whitelist", "file", "-show_entries",
        "stream=codec_type,width,height:format=format_name", "-of", "json", output,
      ], in: dir)
    guard let info = try? JSONSerialization.jsonObject(with: check) as? [String: Any],
      let streams = info["streams"] as? [[String: Any]]
    else { throw DownloadError("Could not verify the resulting media.") }
    let video = streams.first { $0["codec_type"] as? String == "video" }
    let hasAudio = streams.contains { $0["codec_type"] as? String == "audio" }
    guard
      format.audioOnly
        ? (hasAudio && video == nil) : (video != nil && (format.requiresAudio != true || hasAudio))
    else {
      throw DownloadError("Required audio or video is missing. Nothing was published.")
    }
    let container = (info["format"] as? [String: Any])?["format_name"] as? String
    guard container?.split(separator: ",").contains("mp4") == true,
      format.height == 0 || video?["height"] as? Int == format.height
    else {
      throw DownloadError(
        "Output does not match the chosen MP4 resolution. Please inspect the link again.")
    }
    let staged = dir.appendingPathComponent(output)
    let count = try regularBytes(staged)
    try Task.checkCancellation()
    let fd = open(staged.path, O_RDWR | O_NOFOLLOW | O_CLOEXEC)
    guard fd >= 0 else { throw DownloadError("Cannot check the staged media.") }
    defer { close(fd) }
    guard gb_quarantine(fd) == 0, fsync(fd) == 0 else {
      throw DownloadError("Could not securely save the result. Check the disk and folder.")
    }
    try Task.checkCancellation()
    guard gb_publish(staged.path, dest.path) == 0 else {
      throw DownloadError("Could not save. Check for a filename conflict.")
    }
    progress(ProgressEvent(phase: .complete, bytes: count, total: count, bytesPerSecond: 0))
  }
}
private func regularBytes(_ url: URL) throws -> Int64 {
  let attr = try FileManager.default.attributesOfItem(atPath: url.path)
  guard attr[.type] as? FileAttributeType == .typeRegular, let length = attr[.size] as? NSNumber,
    length.int64Value > 0
  else { throw DownloadError("Video source returned an empty or invalid file.") }
  return length.int64Value
}
