import AppKit
import CryptoKit
import GrabbitDesk
import GrabbitEngine
import SwiftUI
import UniformTypeIdentifiers

enum TorrentTab: String, CaseIterable {
  case general = "General"
  case content = "Content"
  case trackers = "Trackers"
  case limits = "Speed limits"
  case labels = "Category & tags"
}
extension Shell {
  var selectedJobs: [Swarm] { swarms.filter { torrentSelection.contains($0.id) } }
  func loadTorrents() {
    do {
      let root = try FileManager.default.url(
        for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
      ).appendingPathComponent("Grabbit")
      let file = root.appendingPathComponent("torrent-history.json")
      if FileManager.default.fileExists(atPath: file.path) {
        let rows = try JSONDecoder().decode([TorrentRecord].self, from: Data(contentsOf: file))
        guard Set(rows.map(\.id)).count == rows.count,
          rows.allSatisfy({
            $0.folder.isFileURL && $0.folder.lastPathComponent == "Grabbit-" + $0.id.uuidString
          })
        else { throw DownloadError("Invalid torrent history") }
        swarms = rows.map { Swarm(record: $0) }
      }
      torrentHistoryURL = file
    } catch {
      desk?.warning = "Could not read torrent history. The original history file is preserved."
    }
  }
  func saveTorrents() {
    guard let file = torrentHistoryURL else { return }
    do {
      let encoder = JSONEncoder()
      encoder.outputFormatting = [.sortedKeys]
      let bytes = try encoder.encode(swarms.map { TorrentRecord($0) })
      if (try? Data(contentsOf: file)) != bytes {
        try bytes.write(to: file, options: .atomic)
      }
    } catch { desk?.warning = "Could not save torrent history. Check disk space." }
  }
  func addMagnet() {
    showingTorrents = true
    magnet = ""
    torrentFile = nil
    panel = .tool(.torrents)
  }
  func chooseTorrentFile() {
    let picker = NSOpenPanel()
    picker.allowedContentTypes = [UTType(filenameExtension: "torrent") ?? .data]
    picker.allowsMultipleSelection = false
    if picker.runModal() == .OK, let url = picker.url {
      showingTorrents = true
      magnet = ""
      torrentFile = url
      panel = .tool(.torrents)
    }
  }
  private func torrentKey(_ source: String, parent: URL) throws -> String {
    let data: Data
    if source.hasPrefix("magnet:?") {
      guard source.utf8.count <= 16384,
        URLComponents(string: source)?.queryItems?.contains(where: { $0.name.lowercased() == "xt" })
          == true
      else { throw DownloadError("Check the magnet link.") }
      data = Data(source.utf8)
    } else {
      let url = URL(fileURLWithPath: source)
      guard url.pathExtension.lowercased() == "torrent",
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 16_000_000
      else { throw DownloadError("Choose a .torrent file under 16 MB.") }
      data = try Data(contentsOf: url)
    }
    return Data(SHA256.hash(data: data + Data(parent.standardizedFileURL.path.utf8)))
      .base64EncodedString()
  }
  private func launchTorrent(
    _ source: String, parent: URL, id: UUID, restore: Bool, record: TorrentRecord? = nil,
    resume: Bool = false
  ) throws -> Swarm {
    guard let script = Bundle.main.url(forResource: "worker", withExtension: "py") else {
      throw DownloadError("Rebuild Grabbit to install the torrent helper.")
    }
    let python = try appPython(resources: script.deletingLastPathComponent())
    return try Swarm(
      source: source, destination: parent, python: python,
      script: script, jobID: id, restore: restore, previous: record, resumeAfterMetadata: resume)
  }
  func addTorrent(_ source: String) throws {
    let key = try torrentKey(source, parent: folder)
    let pref = "torrent." + key
    let previous = UserDefaults.standard.string(forKey: pref).flatMap { UUID(uuidString: $0) }
    if let job = swarms.first(where: { $0.sourceDigest == key }) {
      if job.dormant || job.ended {
        try torrentVault.put(Data(source.utf8), id: job.id)
        try resumeSession(job, start: false)
      }
      focusTorrent(job.id)
      return
    }
    var id = UUID()
    if let previous,
      FileManager.default.fileExists(
        atPath: folder.appendingPathComponent("Grabbit-" + previous.uuidString).path)
    {
      let prompt = NSAlert()
      prompt.messageText = "Recheck existing torrent files?"
      prompt.informativeText =
        "Recheck verifies the earlier pieces in Grabbit-" + previous.uuidString
        + ". Choose New Folder to leave them untouched."
      prompt.addButton(withTitle: "Cancel")
      prompt.addButton(withTitle: "Recheck")
      prompt.addButton(withTitle: "New Folder")
      let answer = prompt.runModal()
      if answer == .alertFirstButtonReturn { return }
      if answer == .alertSecondButtonReturn { id = previous }
    }
    try torrentVault.put(Data(source.utf8), id: id)
    do {
      let job = try launchTorrent(source, parent: folder, id: id, restore: id == previous)
      job.sourceDigest = key
      if !source.hasPrefix("magnet:?") {
        job.title = URL(fileURLWithPath: source).deletingPathExtension().lastPathComponent
      }
      UserDefaults.standard.set(id.uuidString, forKey: pref)
      swarms.insert(job, at: 0)
      focusTorrent(id)
      saveTorrents()
    } catch {
      try? torrentVault.remove(id)
      throw error
    }
  }
  func focusTorrent(_ id: UUID) {
    torrentSelection = [id]
    inspector = .content
    torrentReset += 1
    showingTorrents = true
    magnet = ""
    torrentFile = nil
    panel = nil
  }
  func resumeSession(_ job: Swarm, start: Bool) throws {
    guard let index = swarms.firstIndex(where: { $0.id == job.id }) else { return }
    let source = try torrentVault.string(job.id)
    let parent = job.folder.deletingLastPathComponent()
    guard try torrentKey(source, parent: parent) == job.sourceDigest else {
      throw DownloadError("The torrent source changed. Re-add the original file.")
    }
    let record = TorrentRecord(job)
    let live = try launchTorrent(
      source, parent: parent, id: job.id, restore: true, record: record, resume: start)
    live.seed = job.seed
    live.title = job.title
    swarms[index] = live
  }
  func startSelected() {
    for job in selectedJobs where job.canStart {
      do {
        if job.dormant { try resumeSession(job, start: true) } else { job.send("start") }
      } catch {
        desk?.warning =
          "Cannot resume this torrent. Re-add the same magnet or original .torrent file in the same folder and check Keychain access."
      }
    }
    saveTorrents()
  }
  func pauseSelected() {
    for job in selectedJobs {
      job.cancelPending()
      if job.active { job.send("pause") }
    }
  }
  func removeSelected() {
    let jobs = selectedJobs
    guard !jobs.isEmpty else { return }
    let alert = NSAlert()
    alert.messageText = "Remove \(jobs.count) torrent(s)?"
    alert.informativeText =
      "This stops the selected sessions and removes their saved links. All downloaded and partial files stay on disk."
    alert.addButton(withTitle: "Cancel")
    alert.addButton(withTitle: "Remove")
    guard alert.runModal() == .alertSecondButtonReturn else { return }
    for job in jobs {
      job.close()
      do { try torrentVault.remove(job.id) } catch {
        desk?.warning = "A saved link could not be removed from Keychain."
      }
      swarms.removeAll { $0.id == job.id }
    }
    torrentSelection = []
    saveTorrents()
  }
}

struct TorrentsPanel: View {
  @Bindable var shell: Shell
  @State private var issue = ""
  var body: some View {
    HStack {
      if let file = shell.torrentFile {
        Label(file.lastPathComponent, systemImage: "doc").lineLimit(1).truncationMode(.middle)
          .frame(maxWidth: .infinity, alignment: .leading).modifier(InputSurface())
        Button("Use magnet") { shell.torrentFile = nil }
      } else {
        HStack {
          Image(systemName: "link").foregroundStyle(Theme.gold)
          TextField("Paste a magnet link", text: $shell.magnet).textFieldStyle(.plain)
          Button {
            shell.magnet = NSPasteboard.general.string(forType: .string) ?? ""
          } label: {
            Image(systemName: "doc.on.clipboard").foregroundStyle(Theme.gold)
          }.buttonStyle(.plain).help("Paste magnet link").accessibilityLabel("Paste magnet link")
        }.modifier(InputSurface())
      }
      Button("Open .torrent…") { shell.chooseTorrentFile() }
    }.buttonStyle(WarmButton())
    HStack {
      Image(systemName: "folder").foregroundStyle(Theme.gold)
      Text(shell.folder.path).lineLimit(1).truncationMode(.middle)
      Spacer()
      Button("Change folder…") {
        if let folder = shell.pickFolder(shell.folder) { shell.remember(folder) }
      }
    }.buttonStyle(WarmButton())
    Rule()
    Text(
      "Reading a magnet contacts peers who can see your IP. BitTorrent shares pieces while downloading. Only transfer files you have permission to share."
    ).font(Theme.font(13)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
    if !issue.isEmpty { Text(issue).foregroundStyle(Theme.error) }
    HStack {
      Spacer()
      Button("Add and choose files") {
        do {
          try shell.addTorrent(
            shell.torrentFile?.path ?? shell.magnet.trimmingCharacters(in: .whitespacesAndNewlines))
        } catch { issue = readable(error) }
      }.disabled(
        shell.torrentFile == nil
          && !shell.magnet.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("magnet:?")
      )
      .buttonStyle(WarmButton(primary: true)).keyboardShortcut(.defaultAction)
    }
  }
}
