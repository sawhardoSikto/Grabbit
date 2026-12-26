import AppKit
import GrabbitDesk
import SwiftUI

struct SidePanel: View {
  let shell: Shell
  let desk: Desk
  @State private var expanded = true
  var body: some View {
    let counts = desk.counts
    VStack(spacing: 12) {
      ScrollView {
        VStack(spacing: 3) {
          HStack(spacing: 0) {
            choice(.all, count: desk.items.count)
            Button {
              expanded.toggle()
            } label: {
              Image(systemName: expanded ? "chevron.up" : "chevron.down")
                .font(.system(size: 10, weight: .medium)).frame(width: 23, height: 32)
            }.buttonStyle(.plain).accessibilityLabel(
              expanded ? "Hide file types" : "Show file types")
          }
          if expanded {
            ForEach(GrabbitDesk.Group.categories, id: \.self) { section in
              choice(section, count: counts[section, default: 0], child: true)
            }
          }
          Rule().padding(.vertical, 7)
          Button {
            shell.showingTorrents = true
          } label: {
            HStack {
              Label("Torrents", systemImage: "arrow.down.circle")
              Spacer()
              Text(String(shell.swarms.count)).foregroundStyle(Theme.gold)
            }.padding(.horizontal, 7).frame(height: 34)
          }.buttonStyle(.plain)
          choice(.unfinished, count: counts[.unfinished, default: 0])
          choice(.finished, count: counts[.finished, default: 0])
        }.padding(8).overlay { RoundedRectangle(cornerRadius: Theme.radius).stroke(Theme.stroke) }
      }.scrollIndicators(.hidden)
      DiskCard(shell: shell, disk: shell.disk, refresh: { shell.refreshDisk() })
    }.padding(14).frame(width: Theme.sidebarWidth).background(Theme.sidebar)
  }
  private func choice(_ section: GrabbitDesk.Group, count: Int, child: Bool = false) -> some View {
    let active = section == desk.group
    return Button {
      desk.filter(section)
    } label: {
      HStack(spacing: 9) {
        Image(systemName: section.icon).font(.system(size: child ? 12 : 15)).frame(width: 17)
        Text(section.rawValue).lineLimit(1).minimumScaleFactor(0.82)
        Spacer(minLength: 2)
        Text(String(count)).font(Theme.font(Theme.small)).foregroundStyle(
          active ? Theme.gold : Theme.muted)
      }
      .padding(.leading, child ? 25 : 7).padding(.trailing, 7).frame(height: child ? 28 : 35)
      .foregroundStyle(active ? Theme.gold : Theme.text)
      .background(active ? Theme.highlight : .clear, in: RoundedRectangle(cornerRadius: 8))
      .contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityValue("\(count) items")
  }
}
struct DiskCard: View {
  let shell: Shell
  let disk: Disk
  let refresh: () -> Void
  var body: some View {
    VStack(spacing: 9) {
      HStack {
        Label("Disk Space", systemImage: "externaldrive").font(Theme.font(Theme.body, .semibold))
        Spacer()
        Button(action: refresh) { Image(systemName: "arrow.clockwise").font(.system(size: 11)) }
          .buttonStyle(.plain).help("Refresh disk space").accessibilityLabel("Refresh disk space")
      }
      ZStack(alignment: .bottom) {
        ZStack {
          Circle().trim(from: 0.5, to: 1).stroke(
            Theme.track, style: StrokeStyle(lineWidth: 9, lineCap: .round))
          if let value = disk.used, value > 0 {
            Circle().trim(from: 0.5, to: 0.5 + CGFloat(value) * 0.5).stroke(
              Theme.fill, style: StrokeStyle(lineWidth: 9, lineCap: .round))
          }
        }.frame(width: 100, height: 100).frame(height: 53, alignment: .top)
        Text(disk.used.map { "\(Int(($0*100).rounded()))%" } ?? "—").font(Theme.font(21, .semibold))
      }.padding(.top, 9).accessibilityLabel("Storage used")
      Text(disk.free.map { bytesLabel($0) + " free" } ?? "Storage unavailable").font(Theme.font(12))
        .foregroundStyle(Theme.muted)
      Text(disk.folder.lastPathComponent).lineLimit(1).help(disk.folder.path)
      Button {
        shell.panel = .tool(.cleaner)
      } label: {
        Text("Disk Cleaner").frame(maxWidth: .infinity)
      }
      .buttonStyle(WarmButton(primary: true))
    }.padding(14)
      .background(
        LinearGradient(
          colors: [Color(rgb: 0x503124), Theme.highlight, Theme.sidebar], startPoint: .topLeading,
          endPoint: .bottomTrailing),
        in: RoundedRectangle(cornerRadius: 16)
      )
      .overlay { RoundedRectangle(cornerRadius: 16).stroke(Theme.stroke) }
  }
}
private struct ShareAnchor: NSViewRepresentable {
  let shell: Shell
  func makeNSView(context: Context) -> NSView {
    let view = NSView()
    shell.shareAnchor = view
    return view
  }
  func updateNSView(_ nsView: NSView, context: Context) {}
}
struct ToolbarView: View {
  @Bindable var shell: Shell
  let desk: Desk
  var body: some View {
    let chosen = desk.chosen

    HStack(spacing: 4) {
      HStack(spacing: 7) {
        Image(systemName: "link").font(.system(size: 17))
        TextField("Add URL", text: $shell.input).textFieldStyle(.plain)
          .onSubmit { shell.newDownload() }.accessibilityIdentifier("linkInput")
        Button {
          shell.newDownload()
        } label: {
          Image(systemName: "arrow.down.circle").font(.system(size: 18, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: 34, height: 34).background(
              Theme.fill, in: RoundedRectangle(cornerRadius: 10))
        }.buttonStyle(.plain).help("Add URL (⌘N)").accessibilityLabel("Add URL")
          .accessibilityIdentifier("addURL")
      }.padding(.leading, 12).padding(.trailing, 4).frame(
        minWidth: 165, maxWidth: 270, minHeight: 42
      )
      .background(Theme.field, in: RoundedRectangle(cornerRadius: Theme.radius)).padding(
        .trailing, 7)
      Rule(vertical: true).frame(height: 34)
      ToolbarAction(title: "Resume", icon: "play.fill", tint: Theme.success) {
        desk.resume(desk.selected)
      }
      .disabled(!chosen.contains { $0.stage.resumable } || desk.deleting)
      ToolbarAction(title: "Stop", icon: "stop", tint: Theme.error) { desk.pause(desk.selected) }
        .disabled(!chosen.contains { $0.stage.busy })
      ToolbarAction(title: "Stop All", icon: "stop.circle", tint: Theme.gold) { shell.stopAll() }
        .disabled(!desk.active && !shell.swarms.contains { $0.active || $0.pendingStart })
      Rule(vertical: true).frame(height: 34)
      ToolbarAction(title: "Delete", icon: "trash", tint: Theme.error) { shell.delete() }
        .disabled(chosen.isEmpty || chosen.contains { $0.stage.busy } || desk.deleting)
      ToolbarAction(title: "Options", icon: "gearshape") { shell.panel = .tool(.options) }
      ToolbarAction(title: "Queues", icon: "square.stack.3d.up") { shell.panel = .tool(.queues) }
      ToolbarAction(title: "Schedule", icon: "calendar") { shell.panel = .tool(.schedule) }
      ToolbarAction(title: "Share", icon: "square.and.arrow.up") { shell.share() }
        .background { ShareAnchor(shell: shell) }.disabled(
          chosen.isEmpty || chosen.contains { $0.stage != .complete })
    }.padding(.horizontal, 14).frame(height: Theme.toolbarHeight)
  }
}
struct EmptyList: View {
  let desk: Desk
  let shell: Shell
  var body: some View {
    let empty = desk.items.isEmpty
    VStack(spacing: 12) {
      ZStack {
        Circle().fill(Theme.highlight).frame(width: 83, height: 83)
        if empty {
          Mark(size: 40)
        } else {
          Image(systemName: "magnifyingglass").font(.system(size: 27)).foregroundStyle(Theme.accent)
        }
      }
      Text(empty ? "Your downloads start here" : "No matching downloads").font(
        Theme.font(21, .semibold))
      Text(
        empty
          ? "Paste a file link or drag it into this window."
          : "Try another name or view all downloads."
      )
      .font(Theme.font(14)).foregroundStyle(Theme.muted)
      Button {
        if empty { shell.newDownload() } else { desk.filter(.all) }
      } label: {
        Label(empty ? "Add URL" : "All Downloads", systemImage: empty ? "plus" : "square.stack")
      }.buttonStyle(WarmButton(primary: true)).padding(.top, 6)
    }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.window)
  }
}
struct Footer: View {
  let desk: Desk
  let shell: Shell
  var body: some View {
    let count = desk.visible.count
    HStack(spacing: 13) {
      Toggle(
        "Select All",
        isOn: Binding(
          get: { count > 0 && desk.selected.count == count },
          set: { on in
            if on { desk.selectAll() } else { desk.selected.removeAll() }
          })
      ).toggleStyle(.checkbox).disabled(count == 0)
      Text(desk.selected.isEmpty ? "\(count) items" : "\(desk.selected.count) selected")
        .foregroundStyle(Theme.muted)
      Spacer()
      Button("Speed Test") { shell.panel = .tool(.speed) }.buttonStyle(.link)
      Text("Download speed").foregroundStyle(Theme.muted)
      HStack(spacing: 4) {
        Image(systemName: "arrow.down").font(.system(size: 11))
        Text(String(format: "%.2f", desk.speed * 8 / 1_000_000)).font(Theme.font(15, .bold))
        Text("Mbps").foregroundStyle(Theme.muted)
      }
    }.padding(.horizontal, 24).frame(height: 55)
  }
}

// Both transfer views share the title bar, window inset and search surface.
struct GrabbitHeader<Accessory: View>: View {
  let shell: Shell
  let placeholder: String
  @Binding var search: String
  let finding: FocusState<Bool>.Binding
  @ViewBuilder let accessory: () -> Accessory
  var body: some View {
    HStack(spacing: 14) {
      Button {
        shell.showSidebar.toggle()
      } label: {
        Image(systemName: "sidebar.left").font(.system(size: 16))
      }.buttonStyle(.plain).help("Toggle sidebar").accessibilityLabel("Toggle sidebar")
      Mark()
      Text("Grabbit Download Manager").font(Theme.font(15, .semibold))
      accessory()
      HStack(spacing: 9) {
        Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
        TextField(placeholder, text: $search).textFieldStyle(.plain).focused(finding)
        if !search.isEmpty {
          Button {
            search = ""
          } label: {
            Image(systemName: "xmark.circle.fill")
          }.buttonStyle(.plain).accessibilityLabel("Clear search")
        }
      }.modifier(InputSurface()).frame(width: 260)
    }.padding(.leading, 82).padding(.trailing, Theme.inset).frame(height: 70)
  }
}
