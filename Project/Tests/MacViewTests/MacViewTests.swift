#if os(macOS)
  import SwiftUI
  import AppKit
  import XCTest
  import GrabbitDesk
  import GrabbitEngine
  @testable import GrabbitMac

  // No production Keychain, private downloads or network requests in these tests.
  private struct UnusedVault: LinkVault {
    func save(_ source: Source, id: UUID) throws { throw DownloadError("Not in UI test") }
    func load(_ id: UUID) throws -> Source { throw DownloadError("Not in UI test") }
    func remove(_ id: UUID) throws {}
  }
  @MainActor final class MacViewTests: XCTestCase {
    private func table(_ view: NSView) -> DownloadTable? {
      if let t = view as? DownloadTable { return t }
      for child in view.subviews { if let t = table(child) { return t } }
      return nil
    }
    func testAppKitColumnsAndReuse() async throws {
      _ = NSApplication.shared
      let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      defer { try? FileManager.default.removeItem(at: folder) }
      let desk = try Desk(root: folder, vault: UnusedVault())
      let shell = Shell(testDesk: desk)
      let items = (0..<10000).map {
        Item(
          file: folder.appendingPathComponent("Test-\($0).pdf"), mime: "application/pdf",
          total: Int64($0))
      }
      let list = FileTable(desk: desk, shell: shell, rows: items, selection: [items[0].id])
      let host = NSHostingView(rootView: list)
      let win = NSWindow(
        contentRect: NSRect(x: 20, y: 20, width: 940, height: 630),
        styleMask: [.titled, .resizable], backing: .buffered, defer: false)
      win.isReleasedWhenClosed = false
      defer { win.close() }
      win.contentView = host
      host.layoutSubtreeIfNeeded()
      try await Task.sleep(for: .milliseconds(200))
      let table = try XCTUnwrap(self.table(host))
      XCTAssertEqual(table.numberOfRows, 10000)
      XCTAssertEqual(table.numberOfColumns, 6)
      XCTAssertEqual(table.selectedRow, 0)
      table.scrollRowToVisible(9999)
      table.selectRowIndexes(IndexSet([23, 24]), byExtendingSelection: false)
      XCTAssertEqual(desk.selected, [items[23].id, items[24].id])
      table.sortDescriptors = [NSSortDescriptor(key: "Size", ascending: false)]
      XCTAssertEqual(desk.order, .size)
      XCTAssertFalse(desk.ascending)
    }
    func testToolsAndMagnetRouting() async throws {
      _ = NSApplication.shared
      let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      defer { try? FileManager.default.removeItem(at: folder) }
      let desk = try Desk(root: folder, vault: UnusedVault())
      let shell = Shell(testDesk: desk)
      shell.newDownload("magnet:?xt=urn:btih:test")
      guard case .tool(.torrents)? = shell.panel else {
        return XCTFail("Magnet was handled as a file")
      }
      XCTAssertTrue(shell.swarms.isEmpty)
      XCTAssertEqual(desk.group, .all)
      let page = NSHostingView(rootView: MainView(shell: shell, desk: desk).frame(width: 1100, height: 700))
      page.layoutSubtreeIfNeeded()
      XCTAssertEqual(page.fittingSize.width, 1100, accuracy: 2)
      for tool in Tool.allCases {
        let panel = NSHostingView(rootView: ToolPanel(tool: tool, shell: shell, desk: desk))
        XCTAssertEqual(panel.fittingSize.width, 640, accuracy: 2)
        XCTAssertGreaterThan(panel.fittingSize.height, 80)
      }
    }
    func testTorrentTableUsesDownloadLayout() async throws {
      _ = NSApplication.shared
      let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      defer { try? FileManager.default.removeItem(at: folder) }
      let desk = try Desk(root: folder, vault: UnusedVault())
      let shell = Shell(testDesk: desk)
      let host = NSHostingView(rootView: MainView(shell: shell, desk: desk).frame(width: 990, height: 645))
      let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 990, height: 645),
        styleMask: [.titled, .resizable], backing: .buffered, defer: false)
      window.isReleasedWhenClosed = false
      defer { window.close() }
      window.contentView = host
      host.layoutSubtreeIfNeeded()
      try await Task.sleep(for: .milliseconds(200))
      let t = try XCTUnwrap(self.table(host))
      XCTAssertEqual(t.rowHeight, Theme.rowHeight)
      XCTAssertTrue(t.allowsMultipleSelection)
      XCTAssertEqual(t.tableColumns.map(\.title), [""] + Field.allCases.map(\.rawValue))
      XCTAssertEqual(t.tableColumns.dropFirst().compactMap(\.sortDescriptorPrototype).count, 5)
      XCTAssertEqual(t.numberOfRows, 0)
      XCTAssertEqual(host.fittingSize.width, 990, accuracy: 2)
    }
    func testAddSheetSizing() async throws {
      _ = NSApplication.shared
      let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      defer { try? FileManager.default.removeItem(at: folder) }
      let desk = try Desk(root: folder, vault: UnusedVault())
      let shell = Shell(testDesk: desk)
      let sheet = NSHostingView(rootView: SheetBody(panel: .new, shell: shell, desk: desk))
      XCTAssertEqual(sheet.fittingSize.width, 520, accuracy: 2)
      XCTAssertGreaterThan(sheet.fittingSize.height, 100)
    }
  }
#endif
