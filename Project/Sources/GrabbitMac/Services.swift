import AppKit
import GrabbitDesk
import GrabbitEngine
import Security
import SwiftUI

struct KeychainLinks: LinkVault {
  var service = "com.grabbit.desktop.incomplete"
  private func query(_ id: UUID) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: id.uuidString,
    ]
  }
  func save(_ source: Source, id: UUID) throws {
    try put(try JSONEncoder().encode(source), id: id)
  }
  func put(_ data: Data, id: UUID) throws {
    let key = query(id)
    var fields = key
    fields[kSecValueData as String] = data
    fields[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    var result = SecItemAdd(fields as CFDictionary, nil)
    if result == errSecDuplicateItem {
      result = SecItemUpdate(key as CFDictionary, [kSecValueData as String: data] as CFDictionary)
    }
    guard result == errSecSuccess else {
      throw DownloadError("Could not save the link. Unlock your login Keychain and try again.")
    }
  }
  func string(_ id: UUID) throws -> String {
    var q = query(id)
    q[kSecReturnData as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    var value: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &value) == errSecSuccess,
      let bytes = value as? Data,
      let link = String(data: bytes, encoding: .utf8)
    else {
      throw DownloadError("The saved link is unavailable. Unlock Keychain or use Update Link.")
    }
    return link
  }
  func load(_ id: UUID) throws -> Source {
    let link = try string(id)
    if let stored = try? JSONDecoder().decode(Source.self, from: Data(link.utf8)) {
      _ = try Source(stored.url.absoluteString)
      return stored
    }
    return try Source(link)
  }
  func remove(_ id: UUID) throws {
    let result = SecItemDelete(query(id) as CFDictionary)
    guard result == errSecSuccess || result == errSecItemNotFound else {
      throw DownloadError("Could not clear the saved link from Keychain.")
    }
  }
}

struct Disk {
  let folder: URL
  let used: Double?
  let free: Int64?
  init(_ folder: URL) {
    self.folder = folder
    let info = try? folder.resourceValues(forKeys: [
      .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
    ])
    if let total = info?.volumeTotalCapacity, let available = info?.volumeAvailableCapacity,
      total > 0
    {
      used = max(0, min(1, 1 - Double(available) / Double(total)))
      free = Int64(available)
    } else {
      used = nil
      free = nil
    }
  }
}
enum Panel: Identifiable {
  case tool(Tool)
  case new
  case renew(Item)
  case details(Item)
  case help
  var id: String {
    switch self {
    case .tool(let tool): tool.id
    case .new: "new"
    case .renew(let row): "renew" + row.id.uuidString
    case .details(let row): "info" + row.id.uuidString
    case .help: "help"
    }
  }
}

@MainActor @Observable final class Shell {
  let desk: Desk?
  let bootError: String?
  var input = ""
  var magnet = ""
  var torrentFile: URL?
  var swarms: [Swarm] {
    get { desk?.swarms ?? [] }
    set { desk?.swarms = newValue }
  }
  var inspector = TorrentTab.content
  var torrentHistoryURL: URL?
  let torrentVault = KeychainLinks(service: "com.grabbit.torrent.input")
  let updates = Updates()
  var lastChange = -1
  @ObservationIgnored var ticker: Task<Void, Never>?
  var panel: Panel?
  var preview: URL?
  var showSidebar = true
  var focusSearch = false
  var disk: Disk
  var monitorOnline = true
  var folder: URL
  @ObservationIgnored weak var shareAnchor: NSView?
  init(testDesk: Desk? = nil) {
    let fm = FileManager.default
    let downloads =
      fm.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? fm.homeDirectoryForCurrentUser
    let defaultPath = UserDefaults.standard.string(forKey: "lastFolder") ?? downloads.path
    let initial = fm.fileExists(atPath: defaultPath) ? URL(fileURLWithPath: defaultPath) : downloads
    folder = initial
    disk = Disk(initial)
    if let testDesk {
      desk = testDesk
      bootError = nil
      return
    }
    do {
      let root = try fm.url(
        for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
      ).appendingPathComponent("Grabbit")
      let prefs = UserDefaults.standard
      desk = try Desk(
        root: root, vault: KeychainLinks(),
        maximum: min(16, prefs.object(forKey: "parallel") as? Int ?? 3),
        globalKB: prefs.integer(forKey: "globalKB"))
      bootError = nil
    } catch {
      desk = nil
      bootError = readable(error)
    }
    loadTorrents()
    configure()
  }
  func refreshDisk() { disk = Disk(desk?.chosen.first?.file.deletingLastPathComponent() ?? folder) }
  func newDownload(_ link: String? = nil) {
    if let link { input = link }
    if input.hasPrefix("magnet:?") {
      torrentFile = nil
      magnet = input
      input = ""
      panel = .tool(.torrents)
      return
    }
    panel = .new
  }
  func pickFolder(_ old: URL) -> URL? {
    let picker = NSOpenPanel()
    picker.directoryURL = old
    picker.canChooseDirectories = true
    picker.canChooseFiles = false
    picker.canCreateDirectories = true
    picker.allowsMultipleSelection = false
    picker.prompt = "Choose Folder"
    return picker.runModal() == .OK ? picker.url : nil
  }
  func remember(_ newFolder: URL) {
    folder = newFolder
    UserDefaults.standard.set(newFolder.path, forKey: "lastFolder")
    refreshDisk()
  }
  func resolve(_ item: Item) -> URL? {
    guard item.stage == .complete, let identity = item.identity, fileIdentity(item.file) == identity
    else {
      desk?.warning = "The file is unavailable or has changed. Check its folder in Finder."
      return nil
    }
    return item.file
  }
  func open(_ item: Item) {
    guard item.stage == .complete else {
      panel = .details(item)
      return
    }
    guard let url = resolve(item) else { return }
    if !NSWorkspace.shared.open(url) { desk?.warning = "No application could open that file." }
  }
  func reveal(_ item: Item) {
    if item.media != nil && item.stage != .complete {
      NSWorkspace.shared.open(item.file.deletingLastPathComponent())
      return
    }
    let target = item.stage == .complete ? item.file : item.part
    if FileManager.default.fileExists(atPath: target.path) {
      NSWorkspace.shared.activateFileViewerSelecting([target])
    } else {
      NSWorkspace.shared.open(item.file.deletingLastPathComponent())
    }
  }
  func quickLook(_ item: Item) { preview = resolve(item) }
  func share() {
    guard let view = shareAnchor, let desk else { return }
    let urls = desk.chosen.compactMap { resolve($0) }
    if !urls.isEmpty {
      NSSharingServicePicker(items: urls).show(
        relativeTo: view.bounds, of: view, preferredEdge: .minY)
    }
  }
  func restart(_ item: Item) {
    let alert = NSAlert()
    alert.messageText = "Restart “\(item.name)”?"
    alert.informativeText =
      "Discard the existing partial data for this download and start from the first byte."
    alert.addButton(withTitle: "Cancel")
    alert.addButton(withTitle: "Restart")
    if alert.runModal() == .alertSecondButtonReturn { desk?.resume([item.id], restart: true) }
  }
  var canResume: Bool {
    selectedJobs.contains { $0.canStart } || desk?.chosen.contains { $0.stage.resumable } == true
  }
  var canStop: Bool {
    selectedJobs.contains { $0.active || $0.pendingStart }
      || desk?.chosen.contains { $0.stage.busy } == true
  }
  var canDelete: Bool {
    guard let desk, !desk.deleting else { return false }
    if !selectedJobs.isEmpty { return desk.chosen.isEmpty }
    return !desk.chosen.isEmpty && !desk.chosen.contains { $0.stage.busy }
  }
  func resumeTransfers() {
    if let desk { desk.resume(Set(desk.chosen.map(\.id))) }
    startSelected()
  }
  func pauseTransfers() {
    if let desk { desk.pause(Set(desk.chosen.map(\.id))) }
    pauseSelected()
  }
  func delete() {
    guard canDelete else { return }
    if !selectedJobs.isEmpty {
      removeSelected()
      return
    }
    guard let desk, !desk.selected.isEmpty, !desk.chosen.contains(where: { $0.stage.busy }),
      !desk.deleting
    else { return }
    let ids = Set(desk.chosen.map(\.id))
    let alert = NSAlert()
    alert.messageText =
      ids.count == 1 ? "Remove “\(desk.chosen[0].name)”?" : "Remove \(ids.count) downloads?"
    alert.informativeText =
      "Remove from List keeps files and partial data on disk. Move to Trash also trashes selected downloads or their partials. Both choices forget the links."
    alert.addButton(withTitle: "Cancel")
    alert.addButton(withTitle: "Remove from List")
    alert.addButton(withTitle: "Move to Trash")
    let choice = alert.runModal()
    guard choice == .alertSecondButtonReturn || choice == .alertThirdButtonReturn else { return }
    Task {
      do {
        try await desk.remove(ids, trash: choice == .alertThirdButtonReturn)
        refreshDisk()
      } catch { desk.warning = readable(error) }
    }
  }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
  weak var desk: Desk?
  weak var shell: Shell?
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    shell?.saveTorrents()
    shell?.ticker?.cancel()
    for s in shell?.swarms ?? [] { s.close() }
    guard let desk, desk.active else { return .terminateNow }
    Task {
      await desk.shutdown()
      NSApp.reply(toApplicationShouldTerminate: true)
    }
    return .terminateLater
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
