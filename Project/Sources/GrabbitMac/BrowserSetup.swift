import AppKit
import GrabbitEngine
import SwiftUI

func appPython(resources: URL) throws -> URL {
  #if arch(arm64)
    let cpu = "arm64"
  #else
    let cpu = "x86_64"
  #endif
  if FileManager.default.fileExists(atPath: resources.appendingPathComponent("wheels.json").path) {
    return URL(fileURLWithPath: "/usr/bin/python3")
  }
  let bundled = resources.appendingPathComponent("Runtime-\(cpu)/bin/python3.12")
  guard FileManager.default.isExecutableFile(atPath: bundled.path) else {
    throw DownloadError("Missing helper. Reinstall Grabbit from the disk image.")
  }
  return bundled
}

struct BrowserSetup: View {
  @State private var message = ""
  @State private var busy = false
  var body: some View {
    if let resources = Bundle.main.resourceURL,
      FileManager.default.fileExists(
        atPath: resources.appendingPathComponent("Browsers/register.py").path)
    {
      Text("Chrome extension").font(Theme.font(16, .semibold))
      Text(
        "1. Prepare the extension to enable Send to Grabbit in Chrome. Finder will select the Chromium folder."
      )
      Button(busy ? "Preparing…" : "Prepare Chrome extension") {
        do { try prepare(resources) } catch {
          busy = false
          message = error.localizedDescription
        }
      }.buttonStyle(WarmButton()).disabled(busy)
      Text("2. Open chrome://extensions in Chrome. Turn on Developer mode and click Load unpacked.")
      Text(
        "3. Drag the selected Chromium folder into the chooser, select it and reload your video tab."
      )
      if !message.isEmpty { Text(message).foregroundStyle(Theme.gold).textSelection(.enabled) }
      Text("Replace any previous copy loaded from Downloads. Keep the prepared folder in place.")
        .foregroundStyle(Theme.muted)
    } else {
      Text(
        "Run Setup-Extension.command in the ZIP folder and load the prepared Chromium folder. For the optional Chrome context menu, run Project/Setup-Chrome.command."
      )
    }
  }
  private func prepare(_ resources: URL) throws {
    let fm = FileManager.default
    let from = resources.appendingPathComponent("Browsers")
    let directory = try fm.url(
      for: .applicationSupportDirectory, in: .userDomainMask,
      appropriateFor: nil, create: true
    ).appendingPathComponent("Grabbit/Extensions/0.9.4")
    try fm.createDirectory(at: directory, withIntermediateDirectories: true)
    let copy = directory.appendingPathComponent("Chromium")
    let source = from.appendingPathComponent("Chromium")
    if !fm.fileExists(atPath: copy.path) { try fm.copyItem(at: source, to: copy) }
    guard fm.contentsEqual(atPath: copy.path, andPath: source.path) else {
      throw DownloadError(
        "The existing extension folder changed. Move it aside first at \(copy.path).")
    }
    let host = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/GrabbitHost")
    let child = Process()
    child.executableURL = try appPython(resources: resources)
    child.arguments = [
      "-I", "-B", from.appendingPathComponent("register.py").path, host.path, "--chrome-only",
    ]
    child.standardOutput = FileHandle.nullDevice
    child.terminationHandler = { process in
      let success = process.terminationStatus == 0
      Task { @MainActor in
        busy = false
        message =
          success
          ? copy.path : "Chrome registration failed. The video button can still open Grabbit."
        NSWorkspace.shared.activateFileViewerSelecting([copy])
      }
    }
    busy = true
    try child.run()
  }
}
