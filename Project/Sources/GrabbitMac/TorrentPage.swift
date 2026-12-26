import AppKit
import GrabbitDesk
import SwiftUI

extension TorrentFilter {
  var symbol: String {
    switch self {
    case .all: "square.stack"
    case .downloading: "arrow.down.circle"
    case .seeding: "arrow.up.circle"
    case .complete: "checkmark.circle"
    case .running: "play"
    case .stopped: "pause.circle"
    case .active: "waveform.path.ecg"
    case .inactive: "moon"
    case .stalled: "hourglass"
    case .checking: "arrow.triangle.2.circlepath"
    case .ready: "checklist"
    case .error: "exclamationmark.circle"
    }
  }
}

func torrentRate(_ n: Int) -> String { n > 0 ? bytesLabel(Int64(n)) + "/s" : "0 B/s" }

struct TorrentPage: View {
  @Bindable var shell: Shell
  @State private var filter: TorrentFilter = .all
  @State private var category: String?
  @State private var tag: String?
  @State private var field: TorrentSearch = .name
  @State private var query = ""
  @State private var showDetail = true
  @State private var expanded = false
  @State private var order = TorrentColumn.name
  @State private var ascending = true
  @FocusState private var finding: Bool
  private var chosen: [Swarm] { shell.selectedJobs }
  private func reset() {
    filter = .all
    category = nil
    tag = nil
    query = ""
    field = .name
  }
  var body: some View {
    let rows = shell.swarms.map { $0.row }
    let filtered = rows.filter { row in
      filter.matches(row) && (category == nil || category == row.category)
        && (tag.map { row.tags.contains($0) } ?? true) && row.matches(query, by: field)
    }
    let shown = order.sorted(filtered, ascending: ascending)
    VStack(spacing: 0) {
      GrabbitHeader(shell: shell, placeholder: "Search torrents", search: $query, finding: $finding)
      {
        Image(systemName: "chevron.right").font(.system(size: 10)).foregroundStyle(Theme.muted)
        Text("Torrents").font(Theme.font(15, .semibold)).foregroundStyle(Theme.gold)
        Spacer()
        Button {
          shell.showingTorrents = false
        } label: {
          Label("Downloads", systemImage: "arrow.left")
        }.buttonStyle(.plain).help("Back to downloads (⌘1)")
        Rule(vertical: true).frame(height: 20)
        Menu {
          Picker("Search by", selection: $field) {
            ForEach(TorrentSearch.allCases, id: \.self) { Text($0.rawValue).tag($0) }
          }.pickerStyle(.inline)
        } label: {
          Label(field.rawValue, systemImage: "line.3.horizontal.decrease")
        }.menuStyle(.borderlessButton).fixedSize().help("Search by")
      }
      Rule()
      HStack(spacing: 0) {
        if shell.showSidebar {
          sidebar(rows)
          Rule(vertical: true)
        }
        VStack(spacing: 0) {
          toolbar
          Rule()
          VSplitView {
            ZStack {
              TorrentTable(
                shell: shell, rows: shown, selection: shell.torrentSelection,
                order: $order, ascending: $ascending, showDetail: $showDetail)
              if shown.isEmpty { emptyState(rows.isEmpty).padding(.top, 32) }
            }.frame(minHeight: 174)
            if showDetail, chosen.count == 1, let selected = chosen.first {
              TorrentInspector(shell: shell, job: selected)
                .id(ObjectIdentifier(selected))
                .frame(minHeight: 172, idealHeight: 213, maxHeight: 365)
            }
          }.frame(maxWidth: .infinity, maxHeight: .infinity)
          Rule()
          footer(rows, shown: shown)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }.background(Theme.window).foregroundStyle(Theme.text).font(Theme.font()).tint(Theme.accent)
      .onChange(of: shell.torrentReset) { _, _ in
        reset()
        showDetail = true
      }
      .onChange(of: shown.map(\.id)) { _, ids in shell.torrentSelection.formIntersection(ids) }
      .onChange(of: shell.focusSearch) { _, value in
        if value {
          finding = true
          shell.focusSearch = false
        }
      }
      .onDisappear { shell.saveTorrents() }
  }

  private var toolbar: some View {
    HStack(spacing: 4) {
      Button {
        shell.addMagnet()
      } label: {
        HStack(spacing: 10) {
          Image(systemName: "link").font(.system(size: 17))
          Text("Add magnet").font(Theme.font(14))
          Spacer(minLength: 5)
          Image(systemName: "plus").font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Theme.window).frame(width: 34, height: 34)
            .background(Theme.primary, in: RoundedRectangle(cornerRadius: 10))
        }.padding(.leading, 12).padding(.trailing, 4).frame(
          minWidth: 150, maxWidth: 214, minHeight: 42
        )
        .background(Theme.field, in: RoundedRectangle(cornerRadius: Theme.radius))
        .contentShape(Rectangle())
      }.buttonStyle(.plain).help("Add magnet link").padding(.trailing, 7)
      ToolbarAction(title: "Open file", icon: "doc.badge.plus", tint: Theme.gold) {
        shell.chooseTorrentFile()
      }.help("Open a .torrent file")
      Rule(vertical: true).frame(height: 34)
      ToolbarAction(title: "Resume", icon: "play.fill", tint: Theme.success) {
        shell.startSelected()
      }.disabled(!chosen.contains { $0.canStart })
      ToolbarAction(title: "Pause", icon: "pause", tint: Theme.gold) {
        shell.pauseSelected()
      }.disabled(!chosen.contains { $0.active || $0.pendingStart })
      Rule(vertical: true).frame(height: 34)
      ToolbarAction(title: "Remove", icon: "trash", tint: Theme.error) {
        shell.removeSelected()
      }.disabled(chosen.isEmpty)
      ToolbarAction(title: "Folder", icon: "folder") {
        if let job = chosen.first { NSWorkspace.shared.activateFileViewerSelecting([job.folder]) }
      }.disabled(chosen.count != 1)
      ToolbarAction(title: "Limits", icon: "slider.horizontal.3") {
        shell.inspector = .limits
        showDetail = true
      }.disabled(chosen.count != 1)
      ToolbarAction(
        title: "Details", icon: "rectangle.bottomthird.inset.filled",
        tint: showDetail && chosen.count == 1 ? Theme.gold : Theme.text
      ) {
        showDetail.toggle()
      }.disabled(chosen.count != 1).help("Show or hide torrent details")
    }.padding(.horizontal, 14).frame(height: Theme.toolbarHeight)
  }

  private func sidebar(_ rows: [TorrentRow]) -> some View {
    let core: [TorrentFilter] = [
      .all, .downloading, .seeding, .complete, .stopped, .stalled, .error,
    ]
    let extra = TorrentFilter.allCases.filter { !core.contains($0) }
    return VStack(spacing: 12) {
      ScrollView {
        VStack(spacing: 2) {
          ForEach(core, id: \.self) { status($0, rows) }
          Button {
            expanded.toggle()
          } label: {
            HStack {
              Text(!expanded && extra.contains(filter) ? filter.rawValue : "More statuses")
              Spacer()
              Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.system(size: 10))
            }.padding(.horizontal, 8).frame(height: 28).contentShape(Rectangle())
              .foregroundStyle(extra.contains(filter) ? Theme.gold : Theme.muted)
          }.buttonStyle(.plain)
          if expanded { ForEach(extra, id: \.self) { status($0, rows) } }
          Rule().padding(.vertical, 6)
          filterMenu(
            "All categories", icon: "square.grid.2x2", values: rows.map(\.category),
            value: $category)
          filterMenu("All tags", icon: "tag", values: rows.flatMap(\.tags), value: $tag)
        }.padding(8).overlay {
          RoundedRectangle(cornerRadius: Theme.radius).stroke(Theme.stroke).allowsHitTesting(false)
        }
      }.scrollIndicators(.automatic)
      DiskCard(shell: shell, disk: shell.disk, refresh: { shell.refreshDisk() })
    }.padding(14).frame(width: Theme.sidebarWidth).background(Theme.sidebar)
  }
  private func status(_ item: TorrentFilter, _ rows: [TorrentRow]) -> some View {
    let selected = item == filter
    let count = rows.filter { item.matches($0) }.count
    return Button {
      filter = item
    } label: {
      HStack(spacing: 9) {
        Image(systemName: item.symbol).frame(width: 17)
        Text(item == .all ? "All torrents" : item.rawValue)
        Spacer()
        Text(String(count)).font(Theme.font(Theme.small)).monospacedDigit()
          .foregroundStyle(selected ? Theme.gold : Theme.muted)
      }.padding(.horizontal, 7).frame(height: item == .all ? 35 : 29)
        .foregroundStyle(selected ? Theme.gold : Theme.text)
        .background(selected ? Theme.highlight : .clear, in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityValue("\(count) torrents")
  }
  private func filterMenu(_ title: String, icon: String, values: [String], value: Binding<String?>)
    -> some View
  {
    Menu {
      Button("\(title) (\(values.count))") { value.wrappedValue = nil }
      ForEach(Array(Set(values)).sorted(), id: \.self) { name in
        let label = name.isEmpty ? "Uncategorized" : name
        Button("\(label) (\(values.filter { $0 == name }.count))") { value.wrappedValue = name }
      }
    } label: {
      HStack(spacing: 9) {
        Image(systemName: icon).frame(width: 17)
        Text(value.wrappedValue.map { $0.isEmpty ? "Uncategorized" : $0 } ?? title).lineLimit(1)
        Spacer()
      }.foregroundStyle(value.wrappedValue == nil ? Theme.text : Theme.gold)
    }.menuStyle(.borderlessButton).frame(height: 30).padding(.horizontal, 7)
  }
  private func emptyState(_ empty: Bool) -> some View {
    VStack(spacing: 12) {
      Image(systemName: empty ? "arrow.down.circle" : "magnifyingglass")
        .font(.system(size: 36, weight: .light)).foregroundStyle(Theme.primary)
      Text(empty ? "Add your first torrent" : "No matching torrents")
        .font(Theme.font(Theme.heading, .semibold))
      if empty {
        Text("Drop a .torrent file here or add a magnet link.").foregroundStyle(Theme.muted)
        HStack {
          Button("Open .torrent…") { shell.chooseTorrentFile() }.buttonStyle(
            WarmButton(primary: true))
          Button("Add magnet…") { shell.addMagnet() }.buttonStyle(WarmButton())
        }
      } else {
        Button("Clear filters") { reset() }.buttonStyle(WarmButton())
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.window)
  }
  private func footer(_ rows: [TorrentRow], shown: [TorrentRow]) -> some View {
    HStack(spacing: 13) {
      Toggle(
        "Select All",
        isOn: Binding(
          get: { !shown.isEmpty && shell.torrentSelection.count == shown.count },
          set: { shell.torrentSelection = $0 ? Set(shown.map(\.id)) : [] }
        )
      ).toggleStyle(.checkbox).disabled(shown.isEmpty)
      Text(chosen.isEmpty ? "\(shown.count) of \(rows.count) torrents" : "\(chosen.count) selected")
        .foregroundStyle(Theme.muted)
      Spacer()
      Image(systemName: "gauge.with.dots.needle.50percent").foregroundStyle(Theme.primary).font(
        .system(size: 19))
      Label(torrentRate(rows.reduce(0) { $0 + $1.down }), systemImage: "arrow.down")
        .accessibilityLabel("Total download rate").accessibilityValue(
          torrentRate(rows.reduce(0) { $0 + $1.down }))
      Label(torrentRate(rows.reduce(0) { $0 + $1.up }), systemImage: "arrow.up")
        .accessibilityLabel("Total upload rate").accessibilityValue(
          torrentRate(rows.reduce(0) { $0 + $1.up }))
    }.font(Theme.font()).monospacedDigit().padding(.horizontal, 24).frame(height: 55)
  }
}
