import AppKit
import GrabbitDesk
import GrabbitEngine
import OSLog
import SwiftUI
import UserNotifications

#if canImport(Sparkle)
  import Sparkle
#endif

@MainActor final class Updates {
  #if canImport(Sparkle)
    let controller = SPUStandardUpdaterController(
      startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
    func check() { controller.checkForUpdates(nil) }
  #endif
}
extension Shell {
  func stopAll() {
    desk?.pauseAll()
    for job in swarms {
      job.cancelPending()
      if job.active { job.send("pause") }
    }
  }
  func configure() {
    guard let desk else { return }
    let defaults = UserDefaults.standard
    if let data = defaults.data(forKey: "windowPlan"),
      let p = try? JSONDecoder().decode(WindowPlan.self, from: data)
    {
      desk.plan = p
    }
    desk.startLane = Lane(rawValue: defaults.string(forKey: "newLane") ?? "") ?? .regular
    desk.keepAwake = defaults.object(forKey: "awake") as? Bool ?? true
    desk.onFinish = { [weak self] item, drained in
      self?.complete(item, drained: drained)
    }
    ticker = Task { [weak self] in
      while !Task.isCancelled {
        self?.desk?.tick()
        self?.saveTorrents()
        do { try await Task.sleep(for: .seconds(15)) } catch { return }
      }
    }
  }
  func complete(_ item: Item, drained: Bool) {
    let prefs = UserDefaults.standard
    Logger(subsystem: "com.grabbit.desktop", category: "transfer").info("Download completed")
    if prefs.bool(forKey: "notifications") {
      let c = UNMutableNotificationContent()
      c.title = "Download complete"
      c.body = item.name
      UNUserNotificationCenter.current().add(
        UNNotificationRequest(identifier: item.id.uuidString, content: c, trigger: nil),
        withCompletionHandler: nil)
    }
    guard drained else { return }
    switch prefs.string(forKey: "after") {
    case "Open folder": NSWorkspace.shared.open(item.file.deletingLastPathComponent())
    case "Quit"
    where !swarms.contains(where: { $0.active || (!$0.dormant && !$0.ended && $0.files.isEmpty) }):
      NSApp.terminate(nil)
    case "Sleep"
    where !swarms.contains(where: { $0.active || (!$0.dormant && !$0.ended && $0.files.isEmpty) }):
      let p = Process()
      p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
      p.arguments = ["sleepnow"]
      do { try p.run() } catch { desk?.warning = "Sleep request failed." }
    default: break
    }
  }
  func updateDock() {
    let jobs = desk?.items.filter { $0.stage.busy } ?? []
    let torrents = swarms.filter { $0.active }
    let n = jobs.count + torrents.count
    let fractions =
      jobs.compactMap(\.fraction)
      + torrents.compactMap { $0.total > 0 ? Double($0.done) / Double($0.total) : nil }
    NSApp.dockTile.badgeLabel =
      n == 0
      ? nil
      : (fractions.isEmpty
        ? String(n) : "\(Int(100*fractions.reduce(0,+)/Double(fractions.count)))%")
  }
  func review(_ raw: String) {
    guard raw.utf8.count <= 16384,
      !raw.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
      raw.hasPrefix("magnet:?") || (try? Source(raw)) != nil
    else { return }
    guard panel == nil else {
      desk?.warning = "Close the current panel before sending another link."
      return
    }
    let a = NSAlert()
    a.messageText = "Inspect this link in Grabbit?"
    a.informativeText =
      String(raw.prefix(500)) + "\n\nContinuing can contact this site. Confirm the address first."
    a.addButton(withTitle: "Cancel")
    a.addButton(withTitle: "Review")
    NSApp.activate(ignoringOtherApps: true)
    if a.runModal() == .alertSecondButtonReturn { newDownload(raw) }
  }
  func incoming(_ url: URL) {
    if url.scheme == "grabbit", url.host == "review",
      let raw = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: {
        $0.name == "url"
      })?.value
    {
      review(raw)
    } else if url.scheme == "magnet" {
      review(url.absoluteString)
    } else if url.isFileURL && url.pathExtension.lowercased() == "torrent" {
      showingTorrents = true
      magnet = ""
      torrentFile = url
      panel = .tool(.torrents)
    }
  }
  func clipboardSuggestion() {
    let pb = NSPasteboard.general
    guard UserDefaults.standard.bool(forKey: "clipboard"), panel == nil,
      pb.changeCount != lastChange
    else { return }
    lastChange = pb.changeCount
    if let link = pb.string(forType: .string), link.utf8.count <= 16384,
      link.hasPrefix("magnet:?") || (try? Source(link)) != nil
    {
      input = link
    }
  }
}
struct StatusMenu: View {
  let shell: Shell
  @Environment(\.openWindow) var openWindow
  func show() {
    openWindow(id: "main")
    NSApp.activate(ignoringOtherApps: true)
  }
  var body: some View {
    Button("Show Grabbit") { show() }
    Button("Add URL…") {
      show()
      shell.newDownload("")
    }
    Button("Torrents…") {
      show()
      shell.showingTorrents = true
    }
    Button("Stop all") { shell.stopAll() }
    Divider()
    Button("Quit Grabbit") { NSApp.terminate(nil) }
  }
}
