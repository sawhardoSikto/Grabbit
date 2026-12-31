import AppKit
import GrabbitDesk
import SwiftUI

// Reusable cells keep the number of hosting views proportional to visible rows.
private struct Cell: View {
  let row: Item
  let field: Field?
  let checked: Bool
  let toggle: () -> Void
  var body: some View {
    HStack(spacing: 0) {
      switch field {
      case .none:
        Button(action: toggle) {
          Image(systemName: checked ? "checkmark.square.fill" : "square")
            .font(.system(size: 15)).foregroundStyle(checked ? Theme.accent : Theme.muted)
            .frame(width: 28, height: 32)
        }.buttonStyle(.plain).accessibilityLabel("Select \(row.name)").accessibilityValue(
          checked ? "Selected" : "Not selected")
      case .name:
        Image(systemName: row.group?.icon ?? "doc").font(.system(size: 17)).frame(width: 24)
          .padding(.trailing, 10)
        VStack(alignment: .leading, spacing: 3) {
          Text(row.name).lineLimit(1).truncationMode(.middle).font(Theme.font(14, .semibold))
          Text(row.group?.rawValue ?? "File").font(Theme.font(Theme.small)).foregroundStyle(
            Theme.muted)
        }.help(row.file.path)
      case .size:
        Text(
          (row.media != nil && row.stage != .complete && row.total != nil ? "≈ " : "")
            + bytesLabel(row.total)
        )
        .minimumScaleFactor(0.75)
        .help(row.total.map { "\($0) bytes" } ?? "Unknown total")
      case .status:
        if row.stage == .downloading {
          VStack(alignment: .leading, spacing: 2) {
            Text((row.torrentState == "Stalled" ? "Stalled · " : "") + row.transferLabel)
              .font(Theme.font(12)).monospacedDigit().minimumScaleFactor(0.7).help(
                row.transferLabel)
            if let detail = row.transferDetail {
              Text(detail).font(Theme.font(11)).foregroundStyle(Theme.gold)
            }
            if let fraction = row.fraction {
              GeometryReader { geo in
                Capsule().fill(Theme.track).overlay(alignment: .leading) {
                  Capsule().fill(Theme.fill).frame(width: geo.size.width * CGFloat(fraction))
                }
              }.frame(maxWidth: 108).frame(height: 6)
            }
          }.accessibilityElement(children: .combine)
        } else {
          HStack(spacing: 5) {
            if row.stage == .paused { Image(systemName: "pause.circle") }
            if row.stage == .failed { Image(systemName: "exclamationmark.circle") }
            VStack(alignment: .leading, spacing: 2) {
              Text(row.statusLabel)
              if row.bytes > 0 {
                Text(Item.megabytes(row.bytes) + " MB").font(Theme.font(11)).foregroundStyle(
                  Theme.muted)
              }
            }
          }.foregroundStyle(
            row.stage == .failed ? Theme.error : row.stage == .complete ? Theme.success : Theme.text
          )
          .help(row.error ?? row.stage.rawValue)
        }
      case .remaining: Text(etaLabel(row.eta))
      case .modified: Text(row.modified.formatted(date: .abbreviated, time: .omitted))
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: field == nil ? .center : .leading)
      .padding(.horizontal, field == nil ? 0 : 6)
      .font(Theme.font()).foregroundStyle(Theme.text).lineLimit(1)
  }
}
final class SelectedRow: NSTableRowView {
  override func drawSelection(in dirtyRect: NSRect) {
    let rect = bounds.insetBy(dx: 6, dy: 2)
    let path = NSBezierPath(roundedRect: rect, xRadius: Theme.rowRadius, yRadius: Theme.rowRadius)
    NSGradient(starting: NSColor(Theme.field), ending: NSColor(Theme.highlight))?.draw(
      in: path, angle: 0)
    NSColor(Theme.line).setStroke()
    path.stroke()
  }
}
final class DownloadTable: NSTableView {
  static func surface(_ specs: [(String?, CGFloat, CGFloat)]) -> (NSScrollView, DownloadTable) {
    let scroll = NSScrollView()
    let t = DownloadTable()
    scroll.hasVerticalScroller = true
    scroll.hasHorizontalScroller = true
    scroll.autohidesScrollers = true
    scroll.drawsBackground = false
    scroll.borderType = .noBorder
    t.style = .plain
    t.rowHeight = Theme.rowHeight
    t.backgroundColor = NSColor(Theme.window)
    t.intercellSpacing = NSSize(width: 0, height: 0)
    t.usesAlternatingRowBackgroundColors = false
    t.allowsMultipleSelection = true
    t.allowsEmptySelection = true
    t.allowsColumnResizing = true
    t.allowsColumnReordering = false
    for (field, width, minimum) in specs {
      let name = field ?? "check"
      let col = NSTableColumn(identifier: .init(name))
      col.title = field ?? ""
      col.minWidth = minimum
      col.width = width
      if let field {
        col.resizingMask =
          field == "Name" ? [.autoresizingMask, .userResizingMask] : [.userResizingMask]
        col.sortDescriptorPrototype = NSSortDescriptor(key: name, ascending: true)
      } else {
        col.maxWidth = 42
        col.resizingMask = []
      }
      t.addTableColumn(col)
    }
    t.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
    return (scroll, t)
  }
  var menuForRow: ((Int) -> NSMenu?)?
  var onSpace: (() -> Void)?
  override func menu(for event: NSEvent) -> NSMenu? {
    let i = row(at: convert(event.locationInWindow, from: nil))
    guard i >= 0 else { return nil }
    if !selectedRowIndexes.contains(i) {
      selectRowIndexes(IndexSet(integer: i), byExtendingSelection: false)
    }
    return menuForRow?(i)
  }
  override func keyDown(with event: NSEvent) {
    if event.charactersIgnoringModifiers == " " {
      onSpace?()
      return
    }
    super.keyDown(with: event)
  }
}
struct FileTable: NSViewRepresentable {
  let desk: Desk
  let shell: Shell
  let rows: [Item]
  let selection: Set<UUID>
  func makeCoordinator() -> Coordinator { Coordinator(desk, shell) }
  func makeNSView(context: Context) -> NSScrollView {
    let specs: [(Field?, CGFloat, CGFloat)] = [
      (nil, 42, 42), (.name, 295, 150), (.size, 112, 82), (.status, 206, 160),
      (.remaining, 113, 82), (.modified, 150, 116),
    ]
    let c = context.coordinator
    let (scroll, t) = DownloadTable.surface(specs.map { ($0.0?.rawValue, $0.1, $0.2) })
    t.target = c
    t.doubleAction = #selector(Coordinator.doubleClick(_:))
    t.delegate = c
    t.dataSource = c
    t.menuForRow = { [weak c] row in c?.menu(row) }
    t.onSpace = { [weak c] in c?.look() }
    t.setAccessibilityLabel("Downloads")
    scroll.documentView = t
    return scroll
  }
  func updateNSView(_ scroll: NSScrollView, context: Context) {
    guard let t = scroll.documentView as? DownloadTable else { return }
    let c = context.coordinator
    c.syncing = true
    defer { c.syncing = false }
    let old = c.rows
    let oldSelection = c.selection
    c.rows = rows
    c.selection = selection
    let indices = IndexSet(rows.indices.filter { selection.contains(rows[$0].id) })
    if old.count != rows.count || !old.elementsEqual(rows, by: { $0.id == $1.id }) {
      t.reloadData()
    } else {
      let changed = IndexSet(
        rows.indices.filter { i in
          rows[i] != old[i] || selection.contains(rows[i].id) != oldSelection.contains(rows[i].id)
        })
      if !changed.isEmpty {
        t.reloadData(
          forRowIndexes: changed, columnIndexes: IndexSet(integersIn: 0..<t.numberOfColumns))
      }
    }
    if t.selectedRowIndexes != indices { t.selectRowIndexes(indices, byExtendingSelection: false) }
  }
  @MainActor final class Coordinator: NSObject, NSTableViewDelegate, NSTableViewDataSource {
    let desk: Desk
    let shell: Shell
    var rows = [Item]()
    var selection = Set<UUID>()
    var syncing = false
    init(_ desk: Desk, _ shell: Shell) {
      self.desk = desk
      self.shell = shell
    }
    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
      SelectedRow()
    }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int)
      -> NSView?
    {
      guard let column = tableColumn, rows.indices.contains(row) else { return nil }
      let record = rows[row]
      let key = column.identifier
      let id = record.id
      let content = Cell(
        row: record, field: Field(rawValue: key.rawValue), checked: selection.contains(id)
      ) { [weak self] in
        guard let self else { return }
        if desk.selected.contains(id) { desk.selected.remove(id) } else { desk.selected.insert(id) }
      }
      if let host = tableView.makeView(withIdentifier: key, owner: self) as? NSHostingView<Cell> {
        host.rootView = content
        return host
      }
      let host = NSHostingView(rootView: content)
      host.identifier = key
      host.sizingOptions = []
      return host
    }
    func tableViewSelectionDidChange(_ notification: Notification) {
      guard !syncing, let t = notification.object as? NSTableView else { return }
      desk.selected = Set(
        t.selectedRowIndexes.compactMap { rows.indices.contains($0) ? rows[$0].id : nil })
    }
    func tableView(
      _ tableView: NSTableView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]
    ) {
      guard !syncing, let sort = tableView.sortDescriptors.first, let key = sort.key else { return }
      desk.order = Field(rawValue: key)
      desk.ascending = sort.ascending
    }
    @objc func doubleClick(_ sender: NSTableView) {
      guard rows.indices.contains(sender.clickedRow) else { return }
      let row = rows[sender.clickedRow]
      if row.group == .torrent {
        shell.inspector = .content
        desk.selected = [row.id]
      } else {
        shell.open(row)
      }
    }
    func look() {
      if desk.selected.count == 1, let item = desk.chosen.first, item.stage == .complete {
        shell.quickLook(item)
      }
    }
    func menu(_ row: Int) -> NSMenu? {
      guard rows.indices.contains(row) else { return nil }
      let item = rows[row]
      let menu = NSMenu()
      func add(_ title: String, _ tag: Int) {
        let entry = NSMenuItem(title: title, action: #selector(command(_:)), keyEquivalent: "")
        entry.target = self
        entry.tag = tag
        entry.representedObject = item.id.uuidString
        menu.addItem(entry)
      }
      if desk.selected.count == 1 && item.group == .torrent {
        add("Show in Finder", 10)
        add("Choose files", 11)
        menu.addItem(.separator())
      } else if desk.selected.count == 1 {
        if item.stage == .complete {
          add("Open", 1)
          add("Quick Look", 2)
        }
        add("Reveal in Finder", 3)
        add("Get Info", 4)
        if item.stage.resumable && item.media == nil {
          add("Update Link…", 5)
          add("Restart…", 6)
        }
        menu.addItem(.separator())
      }
      if shell.canResume { add("Resume", 7) }
      if shell.canStop { add("Stop", 8) }
      if shell.canDelete { add("Delete…", 9) }
      return menu
    }
    @objc private func command(_ entry: NSMenuItem) {
      guard let text = entry.representedObject as? String,
        let row = rows.first(where: { $0.id.uuidString == text })
      else { return }
      switch entry.tag {
      case 1: shell.open(row)
      case 2: shell.quickLook(row)
      case 3: shell.reveal(row)
      case 4: shell.panel = .details(row)
      case 5: shell.panel = .renew(row)
      case 6: shell.restart(row)
      case 7: shell.resumeTransfers()
      case 8: shell.pauseTransfers()
      case 9: shell.delete()
      case 10: NSWorkspace.shared.activateFileViewerSelecting([row.file])
      case 11: shell.inspector = .content
      default: break
      }
    }
  }
}
