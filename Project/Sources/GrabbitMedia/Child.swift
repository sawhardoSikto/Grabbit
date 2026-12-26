import Foundation
import GrabbitEngine

#if os(macOS)
  import Darwin
#else
  import Glibc
#endif

private final class Diagnostic: @unchecked Sendable {
  // Written on one reader queue and consumed only after its group has joined.
  private var data = Data()
  func drain(_ input: FileHandle) {
    while true {
      let packet = input.availableData
      if packet.isEmpty { return }
      data.append(packet)
      if data.count > 32768 { data.removeFirst(data.count - 32768) }
    }
  }
  func reason(_ program: String) -> DownloadError {
    let s = String(decoding: data, as: UTF8.self).lowercased()
    if s.contains("drm") {
      return DownloadError("This video is protected. Grabbit cannot save DRM media.")
    }
    if s.contains("login") || s.contains("log in") || s.contains("sign in") || s.contains("private")
      || s.contains("cookie") || s.contains("403")
    {
      return DownloadError(
        "The site requires login or has restricted this video. Use an authorized public link or the site’s download option."
      )
    }
    if s.contains("429") { return DownloadError("The site is limiting requests. Try later.") }
    if s.contains("unsupported url") {
      return DownloadError("No supported video was found on this page.")
    }
    if s.contains("requested format") {
      return DownloadError("The selected format is no longer available. Check the video again.")
    }
    if s.contains("no space left") {
      return DownloadError("Disk full. Choose another volume or free space.")
    }
    if s.contains("timed out") || s.contains("unable to download") || s.contains("network") {
      return DownloadError("Could not reach the video source. Check the network and try again.")
    }
    if program == "ffmpeg" || program == "ffprobe" {
      return DownloadError("Could not merge or verify the chosen streams. Try another format.")
    }
    return DownloadError(
      "The site did not provide a usable public video. It may be unavailable, restricted or unsupported."
    )
  }
}

// Process is started and stopped under lock. Each stream is drained on its own queue.
// No shell, global config, inherited browser session or raw error text is used.
private final class RunningChild: @unchecked Sendable {
  private let lock = NSLock()
  private let process = Process()
  private var cancelled = false
  private var expired = false
  private var finished = false
  func stop(timeout: Bool = false) {
    lock.withLock {
      guard !finished else { return }
      if timeout { expired = true } else { cancelled = true }
      if process.isRunning {
        process.terminate()
        DispatchQueue.global().asyncAfter(deadline: .now() + 3) { [self] in
          lock.withLock {
            if !finished && process.isRunning { _ = kill(process.processIdentifier, SIGKILL) }
          }
        }
      }
    }
  }
  func execute(
    _ program: URL, _ args: [String], input: Data?, cwd: URL, timeout: TimeInterval,
    onLine: (@Sendable (String) -> Void)?
  ) throws -> Data {
    let stdout = Pipe()
    let stderr = Pipe()
    process.executableURL = program
    process.arguments = args
    process.currentDirectoryURL = cwd
    var env = ProcessInfo.processInfo.environment
    for key in env.keys
    where key.hasPrefix("GRABBIT_") || key.hasPrefix("PYTHON") || key.hasPrefix("DYLD_")
      || key.hasPrefix("DENO_")
    { env[key] = nil }
    env["PATH"] = program.deletingLastPathComponent().path + ":/usr/bin:/bin:/usr/sbin:/sbin"
    env["DENO_NO_UPDATE_CHECK"] = "1"
    env["NO_COLOR"] = "1"
    process.environment = env
    process.standardOutput = stdout
    process.standardError = stderr
    // An unlinked, owner-only file avoids a blocked or broken stdin pipe for large metadata.
    var stdin: FileHandle?
    if let input {
      let url = cwd.appendingPathComponent(UUID().uuidString)
      let fd = open(url.path, O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
      guard fd >= 0 else { throw DownloadError("Could not open a private input stream.") }
      let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
      guard unlink(url.path) == 0 else { throw DownloadError("Could not secure the input stream.") }
      try file.write(contentsOf: input)
      try file.seek(toOffset: 0)
      stdin = file
    }
    process.standardInput = stdin ?? FileHandle.nullDevice
    try lock.withLock {
      if cancelled { throw CancellationError() }
      do { try process.run() } catch {
        throw DownloadError("Could not launch the video tool. Run Build-and-Open.command again.")
      }
    }
    defer { lock.withLock { finished = true } }
    let timer = DispatchWorkItem { [weak self] in self?.stop(timeout: true) }
    DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: timer)
    defer { timer.cancel() }
    let diag = Diagnostic()
    let readers = DispatchGroup()
    DispatchQueue.global(qos: .utility).async(group: readers) {
      diag.drain(stderr.fileHandleForReading)
    }
    var data = Data()
    var exceeded = false
    while true {
      let chunk = stdout.fileHandleForReading.availableData
      if chunk.isEmpty { break }
      if exceeded { continue }
      data.append(chunk)
      if let onLine {
        while let index = data.firstIndex(of: 10) {
          onLine(String(decoding: data[..<index], as: UTF8.self))
          data.removeSubrange(...index)
        }
      }
      if data.count > (onLine == nil ? 24 * 1024 * 1024 : 65536) {
        exceeded = true
        stop()
      }
    }
    process.waitUntilExit()
    readers.wait()
    if exceeded { throw DownloadError("Video metadata is too large. Use a single video link.") }
    let flags = lock.withLock { (cancelled, expired) }
    if flags.0 { throw CancellationError() }
    if flags.1 { throw DownloadError("Video operation timed out. Try again later.") }
    guard process.terminationStatus == 0 else { throw diag.reason(program.lastPathComponent) }
    return data
  }
}
extension MediaTools {
  func run(
    _ name: String, _ args: [String], in folder: URL, input: Data? = nil,
    timeout: TimeInterval = 90,
    onLine: (@Sendable (String) -> Void)? = nil
  ) async throws -> Data {
    let child = RunningChild()
    let binary = executable(name)
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        DispatchQueue.global(qos: .utility).async {
          continuation.resume(
            with: Result {
              try child.execute(
                binary, args, input: input, cwd: folder, timeout: timeout, onLine: onLine)
            })
        }
      }
    } onCancel: {
      child.stop()
    }
  }
}
