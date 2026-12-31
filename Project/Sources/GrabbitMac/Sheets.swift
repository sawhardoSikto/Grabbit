import GrabbitDesk
import GrabbitEngine
import GrabbitMedia
import SwiftUI

struct SheetBody: View {
  let panel: Panel
  let shell: Shell
  let desk: Desk
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      switch panel {
      case .tool(let tool): ToolPanel(tool: tool, shell: shell, desk: desk)
      case .new: AddSheet(shell: shell, desk: desk, existing: nil)
      case .renew(let item): AddSheet(shell: shell, desk: desk, existing: item)
      case .details(let initial):
        let item = desk.items.first(where: { $0.id == initial.id }) ?? initial
        SheetHeader(icon: item.group?.icon ?? "doc", title: "Download details", shell: shell)
        Text(item.name).font(Theme.font(17, .semibold)).textSelection(.enabled).lineLimit(2)
        LabeledContent("Status", value: item.stage.rawValue)
        LabeledContent("Queue", value: (item.lane ?? .regular).rawValue)
        LabeledContent("Size", value: bytesLabel(item.total))
        LabeledContent("Received", value: Item.megabytes(item.bytes) + " MB")
        if let size = item.media?.estimated {
          LabeledContent("Source before merge", value: Item.megabytes(size) + " MB")
        }
        if item.stage == .complete { LabeledContent("Saved bytes", value: String(item.bytes)) }
        LabeledContent("File type", value: item.mime)
        if let format = item.media {
          LabeledContent("Audio", value: format.languageLabel)
          LabeledContent("Format", value: format.label + " · " + format.ext.uppercased())
          if item.stage != .complete {
            Text("Resume restarts this video from the beginning.").font(Theme.font(12))
              .foregroundStyle(Theme.muted)
          }
        } else {
          LabeledContent("Connection limit", value: String(item.connections))
        }
        if let sha = item.checksum {
          LabeledContent(sha.count == 32 ? "MD5" : "SHA-256", value: sha).textSelection(.enabled)
        }
        Text(item.file.path).foregroundStyle(Theme.muted).textSelection(.enabled)
        if let error = item.error {
          Text(error).foregroundStyle(Theme.error).textSelection(.enabled).fixedSize(
            horizontal: false, vertical: true)
        }
        Rule()
        HStack {
          Button("Finder") { shell.reveal(item) }.buttonStyle(WarmButton())
          if item.stage.resumable && item.media == nil {
            Button("Update Link") { shell.panel = .renew(item) }.buttonStyle(WarmButton())
            Button("Restart") { shell.restart(item) }.buttonStyle(WarmButton())
          }
          Spacer()
          Button("Done") { shell.panel = nil }.buttonStyle(WarmButton(primary: true))
            .keyboardShortcut(.defaultAction)
        }
      case .help:
        SheetHeader(icon: "questionmark.circle", title: "Grabbit Help", shell: shell)
        Text(
          "Paste a direct HTTP(S) link or a supported public video page. Review the filename and location, then choose Download."
        )
        Text(
          "Stop saves progress. Resume continues where the server supports it. A changed file requires an explicit restart. For an expired URL, use Update Link with a trusted SHA-256."
        )
        Text(
          "Double-click a completed file to open it. Press Space for Quick Look. Use ⌘N to add a link, ⌘F to search and ⌘I to see details."
        )
        Text(
          "Only save content you have permission to download. Respect the site’s terms. Choose an MP4 resolution before downloading. Private or DRM content is not supported."
        )
        Text("Grabbit 0.9.4  •  yt-dlp, Deno, FFmpeg, GRDB and Urbanist").font(Theme.font(12))
          .foregroundStyle(
            Theme.muted)
        Button("Done") { shell.panel = nil }.buttonStyle(WarmButton(primary: true))
          .keyboardShortcut(.defaultAction)
      }
    }.padding(24).frame(width: 520).font(Theme.font(14)).foregroundStyle(Theme.text)
      .background(Theme.sidebar).tint(Theme.accent).preferredColorScheme(.dark)
  }
}
private struct SheetHeader: View {
  let icon: String
  let title: String
  let shell: Shell
  var body: some View {
    HStack {
      Image(systemName: icon).foregroundStyle(Theme.gold)
      Text(title).font(Theme.font(Theme.heading, .semibold))
      Spacer()
      Button {
        shell.panel = nil
      } label: {
        Image(systemName: "xmark").frame(width: 25, height: 25)
      }
      .buttonStyle(.plain).accessibilityLabel("Close")
    }
    Rule()
  }
}
private struct AddSheet: View {
  let shell: Shell
  let desk: Desk
  let existing: Item?
  @State private var link = ""
  @State private var name = ""
  @State private var folder: URL
  @State private var connections = 8
  @State private var perFile = 0
  @State private var custom = false
  @State private var auth = ""
  @State private var cookie = ""
  @State private var referer = ""
  @State private var agent = ""
  @State private var applied: Source?
  @State private var lane: Lane = .regular
  @State private var checksum = ""
  @State private var meta: Metadata?
  @State private var catalog: Catalog?
  @State private var choice: VideoChoice?
  @AppStorage("rememberFormat") private var remember = false
  @AppStorage("preferredFormat") private var preferred = ""
  @State private var forceVideo = false
  @State private var inspecting = false
  @State private var error: String?
  @State private var attempt = 0
  @FocusState private var editing: Bool
  init(shell: Shell, desk: Desk, existing: Item?) {
    self.shell = shell
    self.desk = desk
    self.existing = existing
    _connections = State(
      initialValue: UserDefaults.standard.object(forKey: "connections") as? Int ?? 8)
    _lane = State(initialValue: desk.startLane)
    _folder = State(initialValue: existing?.file.deletingLastPathComponent() ?? shell.folder)
    _link = State(initialValue: existing == nil ? shell.input : "")
    _checksum = State(initialValue: existing?.checksum ?? "")
  }
  var body: some View {
    SheetHeader(icon: catalog == nil ? "link" : "video", title: panelTitle, shell: shell)
    HStack {
      TextField("Paste a file or public video link", text: $link).textFieldStyle(.plain).focused(
        $editing
      )
      .accessibilityIdentifier("sourceURL").onSubmit { attempt += 1 }
      Button {
        if let value = NSPasteboard.general.string(forType: .string) { link = value }
      } label: {
        Image(systemName: "doc.on.clipboard")
      }.buttonStyle(.plain).help("Paste").accessibilityLabel("Paste")
    }.modifier(InputSurface())
      .onChange(of: link) { _, _ in
        applied = nil
        auth = ""
        cookie = ""
        referer = ""
        agent = ""
        meta = nil
        catalog = nil
        choice = nil
        forceVideo = false
        error = nil
        inspecting = false
        attempt += 1
      }
      .task(id: attempt) {
        let value = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        do {
          if value.hasPrefix("magnet:?") {
            shell.newDownload(value)
            return
          }
          let source = try applied ?? Source(value)
          try await Task.sleep(for: .milliseconds(400))
          guard !Task.isCancelled else { return }
          inspecting = true
          if applied == nil && existing == nil && (forceVideo || LinkKind.video(source.url)) {
            try await loadVideo(value)
          } else {
            do {
              let preview = try await desk.inspect(source)
              try Task.checkCancellation()
              let mime = preview.type.lowercased().components(separatedBy: ";").first ?? ""
              let ext = (preview.name as NSString).pathExtension.lowercased()
              let nonMP4 =
                (mime.hasPrefix("video/") && mime != "video/mp4")
                || ["webm", "mov", "mkv", "m4v", "flv", "avi", "ts"].contains(ext)
              if existing == nil && nonMP4 {
                guard applied == nil else {
                  throw DownloadError("Provide a direct MP4 link for this video.")
                }
                try await loadVideo(value)
              } else {
                meta = preview
                name = existing?.name ?? preview.name
                if existing == nil && mime == "video/mp4" && ext != "mp4" {
                  name = (name as NSString).deletingPathExtension + ".mp4"
                }
              }
            } catch let issue as DownloadError
              where existing == nil && applied == nil
              && (issue.description.contains("web or login page")
                || issue.description.contains("Streaming playlist"))
            {
              try Task.checkCancellation()
              try await loadVideo(value)
            }
          }
          error = nil
          inspecting = false
        } catch {
          guard !Task.isCancelled else { return }
          inspecting = false
          self.error = readable(error)
        }
      }
    if existing == nil && catalog == nil {
      DisclosureGroup("Direct file headers", isExpanded: $custom) {
        SecureField("Authorization", text: $auth)
        SecureField("Cookie", text: $cookie)
        TextField("Referrer", text: $referer)
        TextField("User-Agent", text: $agent)
        Button("Apply and check again") {
          do {
            var source = try Source(link)
            guard source.url.scheme?.lowercased() == "https" else {
              throw DownloadError("Use HTTPS with custom headers.")
            }
            source.authorization = auth.isEmpty ? nil : auth
            source.cookie = cookie.isEmpty ? nil : cookie
            source.referer = referer.isEmpty ? nil : referer
            if !agent.isEmpty { source.userAgent = agent }
            applied = source
            meta = nil
            error = nil
            attempt += 1
            custom = false
          } catch { self.error = readable(error) }
        }
      }
    }
    if inspecting {
      HStack {
        ProgressView().controlSize(.small)
        Text("Checking available downloads…")
      }
    }
    if let catalog {
      VideoPicker(
        catalog: catalog, link: $link, choice: $choice, remember: $remember, fileName: $name,
        folder: $folder, shell: shell)
    }
    if let meta {
      HStack(spacing: 11) {
        Image(systemName: "doc").font(.system(size: 22)).foregroundStyle(Theme.accent)
        VStack(alignment: .leading, spacing: 4) {
          Text(meta.type).lineLimit(1)
          Text(
            meta.resumable ? "Resume supported" : "Single stream • stopping may require a restart"
          ).foregroundStyle(Theme.muted).font(Theme.font(12))
        }
        Spacer()
        Text(bytesLabel(meta.length)).font(Theme.font(15, .semibold))
      }
      VStack(alignment: .leading, spacing: 7) {
        Text("File name").foregroundStyle(Theme.muted)
        TextField("File name", text: $name).textFieldStyle(.plain).modifier(InputSurface())
          .disabled(existing != nil)
        HStack {
          Image(systemName: "folder").foregroundStyle(Theme.gold)
          Text(folder.path).lineLimit(1).truncationMode(.middle).help(folder.path)
          Spacer()
          if existing == nil {
            Button("Change…") { if let selected = shell.pickFolder(folder) { folder = selected } }
              .buttonStyle(WarmButton())
          }
        }
      }
      if existing == nil {
        Stepper("Maximum connections    \(connections)", value: $connections, in: 1...16).disabled(
          !meta.resumable)
      } else {
        Text(
          "To reuse a partial from a different URL, provide the trusted SHA-256 for the original file. The server validator must also match."
        )
        .foregroundStyle(Theme.muted).font(Theme.font(12)).fixedSize(
          horizontal: false, vertical: true)
      }
      TextField(
        existing == nil ? "SHA-256 or MD5 (optional)" : "SHA-256 (optional)", text: $checksum
      ).textFieldStyle(.plain).modifier(
        InputSurface())
    }
    if let error {
      HStack(alignment: .firstTextBaseline) {
        Text(error).foregroundStyle(Theme.error).fixedSize(horizontal: false, vertical: true)
          .textSelection(.enabled)
        Spacer()
        if existing == nil && meta == nil && catalog == nil && !forceVideo && !link.isEmpty
          && URL(string: link).map({ !LinkKind.video($0) }) == true
        {
          Button("Try Video") {
            forceVideo = true
            self.error = nil
            attempt += 1
          }.buttonStyle(WarmButton())
        }
        if meta == nil && catalog == nil && !link.isEmpty {
          Button("Retry") {
            self.error = nil
            attempt += 1
          }.buttonStyle(WarmButton())
        }
      }
    }
    if existing == nil && (meta != nil || choice != nil) {
      HStack {
        Picker("Queue", selection: $lane) {
          ForEach(Lane.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        if meta != nil {
          TextField("Limit", value: $perFile, format: .number).frame(width: 68)
          Text("KiB/s · 0 off")
        }
      }
    }
    Rule()
    Text("Only download files you have permission to save.").font(Theme.font(12)).foregroundStyle(
      Theme.muted)
    HStack {
      Spacer()
      Button("Cancel") { shell.panel = nil }.buttonStyle(WarmButton()).keyboardShortcut(
        .cancelAction)
      Button {
        submit()
      } label: {
        Label(existing == nil ? "Download" : "Update and Resume", systemImage: "arrow.down.circle")
      }
      .buttonStyle(WarmButton(primary: true)).keyboardShortcut(.defaultAction)
      .accessibilityIdentifier("startDownload").disabled(
        (meta == nil && choice == nil) || inspecting)
    }
    .onAppear { editing = link.isEmpty }
  }
  private var panelTitle: String {
    if let catalog {
      return catalog.entries.isEmpty ? "Select video resolution" : "Select a playlist item"
    }
    return existing == nil ? "Add URL" : "Update link"
  }
  private func loadVideo(_ value: String) async throws {
    let found = try await desk.inspectVideo(value)
    try Task.checkCancellation()
    catalog = found
    let preferredAudio = found.choices.first?.audioKey
    choice =
      (remember
        ? found.choices.first(where: { $0.audioKey == preferredAudio && $0.preference == preferred }
        ) : nil)
      ?? found.choices.first
    name = found.suggestedName
  }
  private func submit() {
    do {
      let sha = checksum.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
      guard
        sha.isEmpty
          || ((sha.count == 64 || (existing == nil && sha.count == 32))
            && sha.allSatisfy({ $0.isHexDigit }))
      else {
        throw DownloadError(
          "Enter 64 hex digits for SHA-256 or 32 for MD5. Updated links require SHA-256.")
      }
      if let existing {
        try desk.replaceLink(existing.id, link: link, digest: sha.isEmpty ? nil : sha)
      } else {
        let filename = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !filename.isEmpty, !filename.hasPrefix("."), filename.utf8.count <= 220,
          filename.rangeOfCharacter(
            from: CharacterSet(charactersIn: "/\\:").union(.controlCharacters).union(
              .illegalCharacters)) == nil,
          !filename.unicodeScalars.contains(where: {
            (0x202A...0x202E).contains($0.value) || (0x2066...0x2069).contains($0.value)
          })
        else {
          throw DownloadError(
            "Enter a short, visible filename without slashes or control characters.")
        }
        let savedLane = desk.startLane
        desk.startLane = lane
        defer { desk.startLane = savedLane }
        if let choice {
          let finalName =
            filename.lowercased().hasSuffix("." + choice.ext)
            ? filename : filename + "." + choice.ext
          let target = folder.appendingPathComponent(finalName, isDirectory: false)
          try desk.addMedia(link, choice: choice, destination: target)
          preferred = remember ? choice.preference : ""
        } else if let meta {
          let dest = folder.appendingPathComponent(filename, isDirectory: false)
          try desk.add(
            link, metadata: meta, destination: dest, connections: connections,
            checksum: sha.isEmpty ? nil : sha, configured: applied, limitKB: perFile)
        } else {
          return
        }
        shell.remember(folder)
      }
      shell.panel = nil
      shell.input = ""
    } catch { self.error = readable(error) }
  }
}
