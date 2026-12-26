import Foundation
import GrabbitEngine

#if os(macOS)
  import CryptoKit
#endif

public struct MediaTools: Sendable {
  let folder: URL
  let hasDeno: Bool
  func executable(_ name: String) -> URL { folder.appendingPathComponent(name) }
  public static func installed() throws -> MediaTools {
    #if os(macOS)
      let portable = Bundle.main.url(forResource: "BundledMedia", withExtension: "sha256")
      let failure = DownloadError(portable == nil
        ? "Video tools are missing or changed. Run Build-and-Open.command again to verify them."
        : "Video tools are missing or changed. Reinstall Grabbit from the disk image.")
      let manifest: URL
      let directories: [URL]
      if let portable {
        manifest = portable
        directories = [Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers")]
      } else {
        guard let local = Bundle.main.url(forResource: "Media", withExtension: "sha256") else {
          throw failure
        }
        manifest = local
        let root = try FileManager.default.url(
          for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false
        ).appendingPathComponent("Grabbit/Media")
        directories = ["aarch64", "x86_64"].map { root.appendingPathComponent("v4-" + $0) }
      }
      guard let contents = try? String(contentsOf: manifest, encoding: .utf8) else { throw failure }
      for directory in directories {
        if portable == nil,
          (try? String(contentsOf: directory.appendingPathComponent("checksums"), encoding: .utf8))
            != contents { continue }
        for name in ["yt-dlp", "deno", "ffmpeg", "ffprobe"] {
          let tool = directory.appendingPathComponent(name)
          guard FileManager.default.isExecutableFile(atPath: tool.path),
            let data = try? Data(contentsOf: tool, options: .mappedIfSafe)
          else { throw failure }
          let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
          guard
            contents.split(separator: "\n").contains(where: { String($0) == digest + "  " + name })
          else { throw failure }
        }
        return MediaTools(folder: directory, hasDeno: true)
      }
      throw failure
    #else
      throw DownloadError("The development harness needs explicit test tools.")
    #endif
  }
  var base: [String] {
    var a = [
      "--ignore-config", "--no-plugin-dirs", "--no-cache-dir", "--no-remote-components",
      "--no-js-runtimes", "--no-warnings", "--no-color", "--socket-timeout", "20", "--retries", "2",
      "--extractor-retries", "1", "--ffmpeg-location", folder.path,
    ]
    #if os(Linux)
      // Use the configured OS trust roots, including managed TLS proxy certificates.
      a += ["--compat-options", "no-certifi"]
    #endif
    if hasDeno { a += ["--js-runtimes", "deno:" + executable("deno").path] }
    return a
  }
}
