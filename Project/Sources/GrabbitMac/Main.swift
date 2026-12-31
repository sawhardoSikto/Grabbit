import AppKit
import GrabbitDesk
import Network
import QuickLook
import SwiftUI

@main @MainActor struct GrabbitApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
  @State private var shell = Shell()
  var body: some Scene {
    Window("Grabbit Download Manager", id: "main") {
      GroupView(shell: shell)
        .onAppear {
          delegate.desk = shell.desk
          delegate.shell = shell
          NSApp.activate(ignoringOtherApps: true)
        }
        .preferredColorScheme(.dark)
        .frame(minWidth: 990, minHeight: 645)
    }
    .defaultSize(width: 1170, height: 770)
    .windowStyle(.hiddenTitleBar)
    .commands { AppMenus(shell: shell) }
    MenuBarExtra("Grabbit", systemImage: "arrow.down.circle") { StatusMenu(shell: shell) }
  }
}
struct GroupView: View {
  let shell: Shell
  var body: some View {
    if let desk = shell.desk {
      MainView(shell: shell, desk: desk)
    } else {
      ContentUnavailableView(
        "Couldn’t open download history", systemImage: "externaldrive.badge.exclamationmark",
        description: Text(shell.bootError ?? ""))
    }
  }
}
@MainActor struct AppMenus: Commands {
  @Bindable var shell: Shell
  var body: some Commands {
    CommandGroup(replacing: .newItem) {
      Button("Add URL…") { shell.newDownload() }.keyboardShortcut("n").disabled(shell.desk == nil)
      Button("Paste Download Link…") {
        shell.newDownload(NSPasteboard.general.string(forType: .string) ?? "")
      }.keyboardShortcut("v", modifiers: [.command, .shift])
    }
    CommandGroup(replacing: .appSettings) {
      Button("Options…") { shell.panel = .tool(.options) }.keyboardShortcut(",")
      #if canImport(Sparkle)
        Button("Check for Updates…") { shell.updates.check() }
      #endif
    }
    CommandMenu("Tools") {
      Button("Add torrent…") { shell.addMagnet() }.keyboardShortcut("2")
      ForEach(Tool.allCases.filter { $0 != .torrents }) { tool in
        Button(tool.rawValue + "…") { shell.panel = .tool(tool) }
      }
    }
    CommandMenu("Tasks") {
      if let desk = shell.desk {
        Button("Add torrent…") { shell.chooseTorrentFile() }.keyboardShortcut(
          "o", modifiers: [.command, .shift])
        Button("Add magnet…") { shell.addMagnet() }.keyboardShortcut(
          "m", modifiers: [.command, .shift])
        Button("Resume") { shell.resumeTransfers() }.keyboardShortcut("r").disabled(
          !shell.canResume)
        Button("Stop") { shell.pauseTransfers() }.keyboardShortcut(
          "p", modifiers: [.command, .shift]
        ).disabled(!shell.canStop)
        Button("Stop All") { shell.stopAll() }.keyboardShortcut(".", modifiers: [.command, .shift])
          .disabled(!desk.active && !shell.swarms.contains { $0.active || $0.pendingStart })
      }
    }
    CommandMenu("Downloads") {
      if let desk = shell.desk {
        let row = desk.selected.count == 1 ? desk.chosen.first : nil
        Button("Open") { if let row { shell.open(row) } }.keyboardShortcut("o").disabled(
          row?.stage != .complete)
        Button("Quick Look") { if let row { shell.quickLook(row) } }.keyboardShortcut("y").disabled(
          row?.stage != .complete)
        Button("Reveal in Finder") { if let row { shell.reveal(row) } }.keyboardShortcut(
          "f", modifiers: [.command, .shift]
        ).disabled(row == nil)
        Button("Get Info") { if let row { shell.panel = .details(row) } }.keyboardShortcut("i")
          .disabled(row == nil)
        Divider()
        Button("Update Link…") { if let row { shell.panel = .renew(row) } }.disabled(
          row?.stage.resumable != true || row?.media != nil)
        Button("Restart…") { if let row { shell.restart(row) } }.disabled(
          row?.stage.resumable != true || row?.media != nil)
        Button("Delete…") { shell.delete() }.keyboardShortcut(.delete, modifiers: [.command])
          .disabled(!shell.canDelete)
      }
    }
    CommandGroup(after: .sidebar) {
      Button(shell.showSidebar ? "Hide Sidebar" : "Show Sidebar") { shell.showSidebar.toggle() }
        .keyboardShortcut("s", modifiers: [.command, .control])
      Button("Find Download") { shell.focusSearch = true }.keyboardShortcut("f")
      Button("All Downloads") {
        shell.desk?.filter(.all)
      }.keyboardShortcut("1")
    }
    CommandGroup(replacing: .help) {
      Button("Grabbit Help") { shell.panel = .help }
    }
  }
}
struct MainView: View {
  @Bindable var shell: Shell
  @Bindable var desk: Desk
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var hovering = false
  @State private var monitor = NWPathMonitor()
  @FocusState private var finding: Bool
  var body: some View {
    VStack(spacing: 0) {
      GrabbitHeader(
        shell: shell, placeholder: "Search in the list", search: $desk.search, finding: $finding
      ) {
        Spacer()
        Button {
          shell.addMagnet()
        } label: {
          Label("Add torrent", systemImage: "plus.circle")
        }.buttonStyle(WarmButton()).help("Paste a magnet or open a .torrent file")
      }
      Rule()
      HStack(spacing: 0) {
        if shell.showSidebar {
          SidePanel(shell: shell, desk: desk)
          Rule(vertical: true)
        }
        VStack(spacing: 0) {
          ToolbarView(shell: shell, desk: desk)
          Rule()
          if !shell.monitorOnline {
            Label(
              "Offline. Check your network and resume interrupted downloads.",
              systemImage: "wifi.slash"
            )
            .frame(maxWidth: .infinity, alignment: .leading).padding(10).background(Theme.field)
          }
          ZStack {
            FileTable(desk: desk, shell: shell, rows: desk.visible, selection: desk.selected)
            if desk.visible.isEmpty {
              EmptyList(desk: desk, shell: shell).padding(.top, 34)
            }
          }
          Rule()
          if desk.selected.count == 1, let job = shell.selectedJobs.first {
            TorrentInspector(shell: shell, job: job).id(job.id).frame(height: 226)
            Rule()
          }
          Footer(desk: desk, shell: shell)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .font(Theme.font()).foregroundStyle(Theme.text).tint(
      Theme.accent
    )
    .background(
      Theme.window
        .ignoresSafeArea()
    ).ignoresSafeArea(.container, edges: .top)
    .overlay {
      if hovering {
        RoundedRectangle(cornerRadius: Theme.radius).strokeBorder(Theme.accent, lineWidth: 3)
          .allowsHitTesting(false)
      }
    }
    .dropDestination(for: URL.self) { urls, _ in
      guard shell.panel == nil, let url = urls.first else { return false }
      if url.isFileURL {
        guard url.pathExtension.lowercased() == "torrent" else { return false }
        shell.incoming(url)
        return true
      }
      shell.newDownload(url.absoluteString)
      return true
    } isTargeted: {
      hovering = $0
    }
    .onChange(of: shell.focusSearch) { _, focus in
      if focus {
        finding = true
        shell.focusSearch = false
      }
    }
    .onOpenURL { shell.incoming($0) }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
    { _ in shell.clipboardSuggestion() }
    .onChange(of: desk.items.filter { $0.stage.busy }.map { Int(($0.fraction ?? 0) * 100) }) {
      _, _ in shell.updateDock()
    }
    .onChange(of: shell.swarms.map { ($0.active ? 1 : 0) + Int($0.done / 1_048_576) }) { _, _ in
      shell.updateDock()
    }
    .onChange(of: desk.selected) { _, _ in shell.refreshDisk() }
    .onChange(of: desk.active) { _, _ in shell.refreshDisk() }
    .task {
      let ui = shell
      monitor.pathUpdateHandler = { path in
        let online = path.status != .unsatisfied
        Task { @MainActor in ui.monitorOnline = online }
      }
      monitor.start(queue: DispatchQueue(label: "Grabbit.Connectivity"))
      await desk.reconcile()
    }
    .onDisappear {
      monitor.cancel()
      monitor = NWPathMonitor()
    }
    .transaction { transaction in if reduceMotion { transaction.disablesAnimations = true } }
    .quickLookPreview($shell.preview)
    .sheet(item: $shell.panel) { panel in
      if case .tool(let tool) = panel {
        ToolPanel(tool: tool, shell: shell, desk: desk)
      } else {
        SheetBody(panel: panel, shell: shell, desk: desk)
      }
    }
    .alert(
      "Grabbit",
      isPresented: Binding(get: { desk.warning != nil }, set: { if !$0 { desk.warning = nil } })
    ) {
      Button("OK") { desk.warning = nil }
    } message: {
      Text(desk.warning ?? "")
    }
  }
}
