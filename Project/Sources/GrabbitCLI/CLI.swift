import Foundation
import GrabbitEngine

#if os(macOS)
  import Darwin
#else
  import Glibc
#endif

private let usage = """
  Grabbit • Download Engine 0.1
    grabbit                     Interactive transfer to Downloads
    grabbit inspect URL         Preview filename, type, size and resume support
    grabbit get URL -o PATH     Download or resume at the same path
    Use - in place of URL to read a private link from standard input.

    --connections 1…16          Default 8
    --limit BYTES_PER_SECOND    File write budget, 0 for unlimited
    --global-limit N            Shared engine budget, 0 for unlimited
    --sha256 HEX | --md5 HEX    Verify before publishing
    --refresh                   Changed URL, requires trusted SHA-256 and matching metadata
    --restart                   Explicitly discard this job's partial data and start over
    --retries 0…10              Default 4
    --allow-sleep               Do not request a power assertion
    --state DIRECTORY           Private checkpoint directory

  Press Ctrl+C to pause. Repeat with the same URL and output to resume.
  Only download files you have permission to save. Respect each site's terms.
  """
private func logLine(_ message: String) {
  FileHandle.standardError.write(Data((message + "\n").utf8))
}
private func render(_ event: ProgressEvent) {
  let size = event.total.map(String.init) ?? "?"
  let rate = String(format: "%.2f", event.bytesPerSecond / 1_000_000)
  logLine("\(event.phase.rawValue)  \(event.bytes)/\(size) bytes  \(rate) MB/s")
}
private func readAnswer(_ prompt: String) -> String {
  FileHandle.standardOutput.write(Data(prompt.utf8))
  return readLine()?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
}
private func run() async throws {
  let fm = FileManager.default
  let env = ProcessInfo.processInfo.environment
  var root = try fm.url(
    for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
  )
  .appendingPathComponent("Grabbit/Engine")
  var args = Array(CommandLine.arguments.dropFirst())
  let interactive = args.isEmpty
  let action = interactive ? "get" : args.removeFirst()
  if ["--help", "help", "-h"].contains(action) {
    print(usage)
    return
  }
  guard ["inspect", "get"].contains(action) else { throw DownloadError(usage) }
  if interactive {
    print(
      "Grabbit • Paste a direct HTTP(S) file link. Only save content you have permission to download."
    )
  }
  guard interactive || !args.isEmpty else { throw DownloadError(usage) }
  var link = interactive ? readAnswer("Link › ") : args.removeFirst()
  if link == "-" { link = readAnswer("") }
  var source = try Source(link)
  source.authorization = env["GRABBIT_AUTHORIZATION"]
  source.cookie = env["GRABBIT_COOKIE"]
  source.referer = env["GRABBIT_REFERER"]
  if let ua = env["GRABBIT_USER_AGENT"] { source.userAgent = ua }
  var options = Options()
  var global: Int64 = 0
  var target: URL?
  while !args.isEmpty {
    let flag = args.removeFirst()
    switch flag {
    case "--restart": options.restart = true
    case "--refresh": options.refresh = true
    case "--allow-sleep": options.keepAwake = false
    default:
      guard !args.isEmpty else { throw DownloadError("Missing option value.") }
      let value = args.removeFirst()
      switch flag {
      case "-o", "--output": target = URL(fileURLWithPath: value)
      case "--state": root = URL(fileURLWithPath: value)
      case "--connections": options.connections = Int(value) ?? -1
      case "--limit": options.bytesPerSecond = Int64(value) ?? -1
      case "--global-limit": global = Int64(value) ?? -1
      case "--retries": options.retries = Int(value) ?? -1
      case "--sha256", "--md5":
        guard options.checksum == nil, value.count == (flag == "--sha256" ? 64 : 32) else {
          throw DownloadError("Invalid or duplicate checksum.")
        }
        options.checksum = value.lowercased()
      default: throw DownloadError(usage)
      }
    }
  }
  guard (0...10).contains(options.retries), !(options.refresh && options.restart) else {
    throw DownloadError("Invalid retry count or conflicting restart and refresh.")
  }
  let engine = try DownloadEngine(stateDirectory: root, globalBytesPerSecond: global)
  if interactive || action == "inspect" {
    let meta = try await engine.metadata(for: source, retries: options.retries)
    let size = meta.length.map { "\($0) bytes" } ?? "unknown size"
    print("\(meta.name) • \(meta.type) • \(size) • \(meta.resumable ? "resumable":"single stream")")
    if action == "inspect" { return }
    let folder = try fm.url(
      for: .downloadsDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    let output = folder.appendingPathComponent(meta.name)
    print("Save to \(output.path)")
    if fm.fileExists(atPath: output.path) {
      throw DownloadError("File already exists. Use get with another output name.")
    }
    let partial = fm.fileExists(atPath: output.path + ".grabbit")
    if partial {
      let answer = readAnswer(
        "Partial file found. Resume [y], erase partial and restart [restart], cancel [Enter] › ")
      if answer == "restart" {
        options.restart = true
      } else if answer.lowercased() != "y" {
        return
      }
    } else if readAnswer("Download? [y/N] › ").lowercased() != "y" {
      return
    }
    target = output
  }
  guard let target else { throw DownloadError("Provide -o PATH for a new file.") }
  try await engine.download(source, to: target, options: options, progress: render)
  print("Saved \(target.path)")
}
@main enum CLI {
  static func main() async {
    signal(SIGINT, SIG_IGN)
    signal(SIGTERM, SIG_IGN)
    let task = Task.detached { try await run() }
    let signals = [SIGINT, SIGTERM].map { sig in
      let handler = DispatchSource.makeSignalSource(signal: sig, queue: .global())
      handler.setEventHandler { task.cancel() }
      handler.resume()
      return handler
    }
    defer { for source in signals { source.cancel() } }
    do { try await task.value } catch is CancellationError {
      logLine("Paused. Repeat with the same destination to resume.")
      exit(130)
    } catch let error as DownloadError {
      logLine("Grabbit • " + error.description)
      exit(1)
    } catch {
      logLine(
        "Local storage or database failure (\((error as NSError).code)). Check permissions and free space."
      )
      exit(1)
    }
  }
}
