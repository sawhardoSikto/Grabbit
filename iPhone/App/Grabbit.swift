import AppIntents
import CoreTransferable
import PhotosUI
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

private struct PickedMovie: Transferable {
  let url: URL
  static var transferRepresentation: some TransferRepresentation {
    FileRepresentation(importedContentType: .movie) { movie in
      let ext = movie.file.pathExtension.lowercased()
      guard ["mp4", "mov", "m4v"].contains(ext) else { throw AudioIssue.invalidSource }
      let fm = FileManager.default
      let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
      try fm.createDirectory(at: dir, withIntermediateDirectories: true)
      let target = dir.appendingPathComponent(movie.file.lastPathComponent)
      do {
        try fm.copyItem(at: movie.file, to: target)
        return PickedMovie(url: target)
      } catch {
        try? fm.removeItem(at: dir)
        throw error
      }
    }
  }
}

@MainActor final class Downloads: ObservableObject {
  static let shared = Downloads()
  @Published var link = ""
  @Published var query = ""
  @Published var entries = [URL]()
  @Published var status = ""
  @Published var progress: Double?
  @Published var task: URLSessionDownloadTask?
  let folder = URL.documentsDirectory
  func reload() {
    entries =
      ((try? FileManager.default.contentsOfDirectory(
        at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? [])
      .filter { !$0.hasDirectoryPath }.sorted {
        $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
      }
  }
  @Published var conversion: Task<Void, Never>?
  var busy: Bool { task != nil || conversion != nil }
  func stop() {
    task?.cancel()
    conversion?.cancel()
  }
  func loadMovie(_ item: PhotosPickerItem) {
    guard !busy else { return }
    progress = nil
    status = "Opening video…"
    conversion = Task {
      do {
        guard let movie = try await item.loadTransferable(type: PickedMovie.self) else {
          throw AudioIssue.invalidSource
        }
        conversion = nil
        let dir = movie.url.deletingLastPathComponent()
        if Task.isCancelled {
          try? FileManager.default.removeItem(at: dir)
          status = "Cancelled"
          return
        }
        convert(movie.url, cleanup: dir)
      } catch {
        conversion = nil
        status = error.localizedDescription
      }
    }
  }
  func saved(_ file: URL) {
    progress = nil
    query = ""
    status = "Saved · " + file.lastPathComponent
    reload()
  }
  func convert(_ url: URL, cleanup: URL? = nil) {
    guard !busy else { return }
    let scoped = url.startAccessingSecurityScopedResource()
    status = "Preparing MP3…"
    progress = nil
    conversion = Task {
      defer {
        if scoped { url.stopAccessingSecurityScopedResource() }
        if let cleanup { try? FileManager.default.removeItem(at: cleanup) }
        conversion = nil
      }
      do {
        let result = try await AudioExport.save(url, to: folder) { percent in
          DispatchQueue.main.async {
            guard self.conversion != nil else { return }
            self.progress = Double(percent) / 100
            self.status = "Encoding MP3 · \(percent)%"
          }
        }
        saved(result)
      } catch is CancellationError { status = "Cancelled" } catch {
        status = error.localizedDescription
      }
    }
  }
  func add(_ url: URL, mp3Only: Bool = false) throws {
    guard !busy else { throw FileIssue.busy }
    _ = try Files.checked(url)
    let dest =
      mp3Only
      ? FileManager.default.temporaryDirectory.appendingPathComponent(
        UUID().uuidString, isDirectory: true) : folder
    try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
    status = "Connecting…"
    progress = nil
    let transfer = Transfer(folder: dest, videoOnly: false) { bytes, total in
      DispatchQueue.main.async {
        self.progress = total > 0 ? min(1, Double(bytes) / Double(total)) : nil
        self.status =
          total > 0
          ? "\(Int((self.progress ?? 0)*100))% · \(Files.mb(bytes)) / \(Files.mb(total))"
          : Files.mb(bytes)
      }
    } finish: { result in
      DispatchQueue.main.async {
        self.task = nil
        switch result {
        case .success(let url):
          if mp3Only { self.convert(url, cleanup: dest) } else { self.saved(url) }
        case .failure(let error):
          if mp3Only { try? FileManager.default.removeItem(at: dest) }
          self.status = error.localizedDescription
        }
      }
    }
    task = try transfer.start(url)
    link = ""
  }
}
struct DownloadWithGrabbit: AppIntent {
  static var title: LocalizedStringResource = "Download with Grabbit"
  static var description = IntentDescription(
    "Start saving one direct HTTPS file to Grabbit in Files.")
  static var openAppWhenRun: Bool = true
  @Parameter(title: "Link") var link: URL
  @MainActor func perform() async throws -> some IntentResult {
    try Downloads.shared.add(link)
    return .result()
  }
}
struct DownloadMP3: AppIntent {
  static var title: LocalizedStringResource = "Save MP3 with Grabbit"
  static var description = IntentDescription(
    "Save an MP3 or extract audio from a direct MP4 link. Keep Grabbit open.")
  static var openAppWhenRun: Bool = true
  @Parameter(title: "Media URL") var link: URL
  @MainActor func perform() async throws -> some IntentResult {
    try Downloads.shared.add(link, mp3Only: true)
    return .result()
  }
}
@main struct GrabbitApp: App {
  var body: some Scene { WindowGroup { LibraryView() } }
}
struct LibraryView: View {
  @ObservedObject var store = Downloads.shared
  @Environment(\.scenePhase) private var scene
  @State private var preview: URL?
  @State private var picking = false
  @State private var movie: PhotosPickerItem?
  @State private var importing = false
  @State private var audioOnly = false
  let orange = Color(red: 1, green: 0.60, blue: 0.34)
  let panel = Color(red: 0.21, green: 0.14, blue: 0.1)
  var body: some View {
    NavigationStack {
      VStack(spacing: 16) {
        Picker("Download type", selection: $audioOnly) {
          Text("Any file").tag(false)
          Text("MP3 audio").tag(true)
        }.pickerStyle(.segmented).disabled(store.busy).padding(.horizontal)
        HStack {
          Image(systemName: audioOnly ? "music.note" : "link").foregroundStyle(orange)
          TextField(
            audioOnly ? "Direct MP3 or MP4 link" : "Paste a direct HTTPS link", text: $store.link
          )
          .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
          .onSubmit { submit() }
          Button(action: submit) {
            Image(systemName: "arrow.down.circle").font(.title2).padding(9).background(
              orange.gradient, in: RoundedRectangle(cornerRadius: 12)
            ).foregroundStyle(.black)
          }.disabled(store.busy).accessibilityLabel("Download")
        }.padding(10).background(panel, in: RoundedRectangle(cornerRadius: 18)).padding(.horizontal)
        Menu {
          Button("Photos", systemImage: "photo.on.rectangle") { picking = true }
          Button("Files", systemImage: "folder") { importing = true }
        } label: {
          HStack(spacing: 10) {
            Image(systemName: "waveform.circle.fill").font(.title2)
            Text("Convert a file to MP3").font(.subheadline.bold())
            Spacer()
            Image(systemName: "chevron.right").font(.caption)
          }.padding(.horizontal, 15).padding(.vertical, 10)
            .background(orange.opacity(0.11), in: RoundedRectangle(cornerRadius: 14))
        }.padding(.horizontal).disabled(store.busy)
          .photosPicker(isPresented: $picking, selection: $movie, matching: .videos)
          .onChange(of: movie) { _, item in
            if let item {
              movie = nil
              store.loadMovie(item)
            }
          }
          .fileImporter(isPresented: $importing, allowedContentTypes: [.movie, .audio]) { result in
            do { store.convert(try result.get()) } catch {
              store.status = error.localizedDescription
            }
          }
        if !store.status.isEmpty {
          VStack(alignment: .leading, spacing: 8) {
            HStack {
              Text(store.status).font(.footnote.monospacedDigit())
              Spacer()
              if store.busy { Button("Stop") { store.stop() } }
            }
            if store.busy { ProgressView(value: store.progress) }
          }.padding(.horizontal)
        }
        HStack {
          Text("All Downloads").font(.headline)
          Spacer()
          Text("\(store.entries.count)").foregroundStyle(orange)
        }.padding(.horizontal)
        if store.entries.isEmpty {
          Spacer()
          ContentUnavailableView(
            "Save your first file", systemImage: "arrow.down.to.line.circle",
            description: Text(
              audioOnly
                ? "Paste a direct media link or choose a recording from Files. For a video in Photos, use Share → Download with Grabbit."
                : "Paste a direct file link above. To save an MP4 to Photos, use Share → Download with Grabbit."
            ))
          Spacer()
        } else {
          List(
            store.entries.filter {
              store.query.isEmpty || $0.lastPathComponent.localizedStandardContains(store.query)
            }, id: \.self
          ) { file in
            HStack(spacing: 12) {
              Image(
                systemName: file.pathExtension == "mp3"
                  ? "music.note" : (file.pathExtension == "mp4" ? "film" : "doc")
              ).foregroundStyle(
                orange)
              Button {
                preview = file
              } label: {
                VStack(alignment: .leading, spacing: 5) {
                  Text(file.lastPathComponent).lineLimit(1).truncationMode(.middle)
                  Text(
                    "Complete · "
                      + Files.mb(
                        Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0))
                  )
                  .foregroundStyle(.secondary).font(.caption)
                }
              }.buttonStyle(.plain)
              Spacer()
              ShareLink(item: file) { Image(systemName: "square.and.arrow.up") }.buttonStyle(
                .borderless)
            }.listRowBackground(panel)
              .contextMenu {
                Button("Convert to MP3", systemImage: "waveform") { store.convert(file) }.disabled(
                  store.busy)
                ShareLink(item: file)
              }
          }.listStyle(.insetGrouped).scrollContentBackground(.hidden)
        }
        VStack(spacing: 3) {
          Text("Files → On My iPhone → Grabbit")
          Link("MP3 by LAME", destination: URL(string: "https://lame.sourceforge.io/")!)
        }.font(.caption).foregroundStyle(.secondary)
      }.padding(.vertical).background(Color(red: 0.12, green: 0.086, blue: 0.067).ignoresSafeArea())
        .navigationTitle("Grabbit").searchable(text: $store.query, prompt: "Search files")
        .quickLookPreview($preview).onAppear { store.reload() }
        .onChange(of: scene) { _, phase in if phase == .active { store.reload() } }
    }.preferredColorScheme(.dark).tint(orange)
  }
  func submit() {
    guard !store.busy else { return }
    do {
      guard let url = URL(string: store.link.trimmingCharacters(in: .whitespacesAndNewlines)) else {
        throw FileIssue.invalid
      }
      try store.add(url, mp3Only: audioOnly)
    } catch { store.status = error.localizedDescription }
  }
}

struct GrabbitActions: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: DownloadMP3(), phrases: ["Save MP3 with \(.applicationName)"],
      shortTitle: "Save MP3", systemImageName: "waveform")
    AppShortcut(
      intent: DownloadWithGrabbit(), phrases: ["Download with \(.applicationName)"],
      shortTitle: "Download file", systemImageName: "arrow.down.circle")
  }
}
