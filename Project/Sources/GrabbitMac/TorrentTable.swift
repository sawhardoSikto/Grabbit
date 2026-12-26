import AppKit
import GrabbitDesk
import SwiftUI

extension TorrentRow {
  var displayStatus: TorrentFilter {
    if failed { return .error }
    if stalled { return .stalled }
    if loading || state == "Checking" { return .checking }
    if state == "Seeding" { return .seeding }
    if state == "Choose files" { return .ready }
    if state == "Complete" { return .complete }
    return running ? .downloading : .stopped
  }
  var statusTint: Color {
    switch displayStatus {
    case .error: Theme.error
    case .seeding, .complete: Theme.success
    case .downloading, .ready, .stalled: Theme.gold
    default: Theme.muted
    }
  }
}

struct TorrentMeter: View {
  let row: TorrentRow
  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(row.loading ? "—" : row.progress.formatted(.percent.precision(.fractionLength(1))))
        .monospacedDigit()
      GeometryReader { geo in
        Capsule().fill(Theme.track).overlay(alignment: .leading) {
          Capsule().fill(Theme.fill).frame(width: geo.size.width * CGFloat(row.progress))
        }
      }.frame(height: 6)
    }.accessibilityElement(children: .combine).accessibilityLabel("Download progress")
      .accessibilityValue(row.loading ? "Waiting" : row.progress.formatted(.percent))
  }
}

private struct TorrentCell: View {
  let row: TorrentRow
  let column: TorrentColumn?
  let checked: Bool
  let toggle: () -> Void
  var body: some View {
    HStack(spacing: 0) {
      switch column {
      case .none:
        Button(action: toggle) {
          Image(systemName: checked ? "checkmark.square.fill" : "square")
            .font(.system(size: 15)).foregroundStyle(checked ? Theme.accent : Theme.muted)
            .frame(width: 28, height: 32)
        }.buttonStyle(.plain).accessibilityLabel("Select \(row.name)")
          .accessibilityValue(checked ? "Selected" : "Not selected")
      case .name:
        Image(systemName: row.displayStatus.symbol).font(.system(size: 17))
          .foregroundStyle(row.statusTint).frame(width: 22).padding(.trailing, 8)
        VStack(alignment: .leading, spacing: 3) {
          Text(row.name).font(Theme.font(14, .semibold)).truncationMode(.middle)
          Text(
            ([row.category.isEmpty ? "Torrent" : row.category] + row.tags).joined(separator: " · ")
          )
          .font(Theme.font(Theme.small)).foregroundStyle(Theme.muted)
        }.help(row.name)
      case .size: Text(row.loading ? "—" : bytesLabel(row.total))
      case .progress: TorrentMeter(row: row)
      case .status: Text(row.label).foregroundStyle(row.statusTint).help(row.state)
      case .seeds: Text(String(row.seeds)).monospacedDigit()
      case .peers: Text(String(row.peers)).monospacedDigit()
      case .down:
        Text(torrentRate(row.down)).foregroundStyle(row.down > 0 ? Theme.text : Theme.muted)
      case .up: Text(torrentRate(row.up)).foregroundStyle(row.up > 0 ? Theme.text : Theme.muted)
      case .eta: Text(row.eta == Int.max ? "—" : etaLabel(row.eta))
      }
    }.frame(
      maxWidth: .infinity, maxHeight: .infinity, alignment: column == nil ? .center : .leading
    )
    .padding(.horizontal, column == nil ? 0 : 6)
    .lineLimit(1).minimumScaleFactor(0.84).font(Theme.font()).foregroundStyle(Theme.text)
  }
}

struct TorrentTable: NSViewRepresentable {
  let shell: Shell
  let rows: [TorrentRow]
  let selection: Set<UUID>
  @Binding var order: TorrentColumn
  @Binding var ascending: Bool
  @Binding var showDetail: Bool

  func makeCoordinator() -> Coordinator { Coordinator(self) }
  func makeNSView(context: Context) -> NSScrollView {
    let specs: [(TorrentColumn?, CGFloat, CGFloat)] = [
      (nil, 42, 42), (.name, 211, 149), (.size, 82, 70), (.progress, 102, 82),
      (.status, 105, 92), (.seeds, 57, 50), (.peers, 57, 50),
      (.down, 88, 78), (.up, 88, 78), (.eta, 87, 68),
    ]
    let (scroll, t) = DownloadTable.surface(specs.map { ($0.0?.rawValue, $0.1, $0.2) })
    let c = context.coordinator
    t.sortDescriptors = [NSSortDescriptor(key: order.rawValue, ascending: ascending)]
    t.target = c
    t.doubleAction = #selector(Coordinator.doubleClick(_:))
    t.delegate = c
    t.dataSource = c
    t.menuForRow = { [weak c] i in c?.menu(i) }
    t.onSpace = { [weak c] in c?.toggleDetail() }
    t.setAccessibilityLabel("Torrent transfers")
    scroll.documentView = t
    return scroll
  }
  func updateNSView(_ scroll: NSScrollView, context: Context) {
    guard let t = scroll.documentView as? DownloadTable else { return }
    let c = context.coordinator
    c.syncing = true
    defer { c.syncing = false }
    let old = c.owner
    c.owner = self
    if !c.initialized || !old.rows.elementsEqual(rows, by: { $0.id == $1.id }) {
      t.reloadData()
      c.initialized = true
    } else {
      let changed = IndexSet(
        rows.indices.filter { i in
          let id = rows[i].id
          return old.rows[i] != rows[i] || old.selection.contains(id) != selection.contains(id)
        })
      if !changed.isEmpty {
        t.reloadData(
          forRowIndexes: changed, columnIndexes: IndexSet(integersIn: 0..<t.numberOfColumns))
      }
    }
    let indices = IndexSet(rows.indices.filter { selection.contains(rows[$0].id) })
    if t.selectedRowIndexes != indices { t.selectRowIndexes(indices, byExtendingSelection: false) }
    if selection.count == 1, selection != old.selection, let i = indices.first {
      t.scrollRowToVisible(i)
    }
  }

  @MainActor final class Coordinator: NSObject, NSTableViewDelegate, NSTableViewDataSource {
    var owner: TorrentTable
    var syncing = false
    var initialized = false
    init(_ owner: TorrentTable) { self.owner = owner }
    func numberOfRows(in tableView: NSTableView) -> Int { owner.rows.count }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
      SelectedRow()
    }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int)
      -> NSView?
    {
      guard let key = tableColumn?.identifier, owner.rows.indices.contains(row) else { return nil }
      let record = owner.rows[row]
      let id = record.id
      let content = TorrentCell(
        row: record, column: TorrentColumn(rawValue: key.rawValue),
        checked: owner.selection.contains(id)
      ) { [weak self] in
        guard let shell = self?.owner.shell else { return }
        if shell.torrentSelection.contains(id) {
          shell.torrentSelection.remove(id)
        } else {
          shell.torrentSelection.insert(id)
        }
      }
      if let host = tableView.makeView(withIdentifier: key, owner: self)
        as? NSHostingView<TorrentCell>
      {
        host.rootView = content
        return host
      }
      let host = NSHostingView(rootView: content)
      host.identifier = key
      host.sizingOptions = []
      return host
    }
    func tableViewSelectionDidChange(_ note: Notification) {
      guard !syncing, let t = note.object as? NSTableView else { return }
      owner.shell.torrentSelection = Set(
        t.selectedRowIndexes.compactMap {
          owner.rows.indices.contains($0) ? owner.rows[$0].id : nil
        })
    }
    func tableView(
      _ tableView: NSTableView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]
    ) {
      guard !syncing, let sort = tableView.sortDescriptors.first,
        let key = sort.key, let field = TorrentColumn(rawValue: key)
      else { return }
      owner.order = field
      owner.ascending = sort.ascending
    }
    func toggleDetail() {
      if owner.shell.torrentSelection.count == 1 { owner.showDetail.toggle() }
    }
    @objc func doubleClick(_ sender: NSTableView) {
      guard owner.rows.indices.contains(sender.clickedRow) else { return }
      owner.shell.torrentSelection = [owner.rows[sender.clickedRow].id]
      owner.shell.inspector = .content
      owner.showDetail = true
    }
    func menu(_ row: Int) -> NSMenu? {
      guard owner.rows.indices.contains(row) else { return nil }
      let menu = NSMenu()
      menu.autoenablesItems = false
      func add(_ title: String, _ tag: Int, _ enabled: Bool = true) {
        let entry = NSMenuItem(title: title, action: #selector(command(_:)), keyEquivalent: "")
        entry.target = self
        entry.tag = tag
        entry.isEnabled = enabled
        menu.addItem(entry)
      }
      let jobs = owner.shell.selectedJobs
      add("Start or resume", 1, jobs.contains { $0.canStart })
      add("Pause", 2, jobs.contains { $0.active || $0.pendingStart })
      menu.addItem(.separator())
      add("Choose files", 3, jobs.count == 1)
      add("Category & tags", 4, jobs.count == 1)
      add("Reveal in Finder", 5, jobs.count == 1)
      menu.addItem(.separator())
      add("Remove…", 6)
      return menu
    }
    @objc private func command(_ sender: NSMenuItem) {
      let shell = owner.shell
      switch sender.tag {
      case 1: shell.startSelected()
      case 2: shell.pauseSelected()
      case 3, 4:
        shell.inspector = sender.tag == 3 ? .content : .labels
        owner.showDetail = true
      case 5:
        if let job = shell.selectedJobs.first {
          NSWorkspace.shared.activateFileViewerSelecting([job.folder])
        }
      case 6: shell.removeSelected()
      default: break
      }
    }
  }
}
