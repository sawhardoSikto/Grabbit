import AppKit
import GrabbitDesk
import SwiftUI

struct TorrentInspector: View {
  @Bindable var shell: Shell
  @Bindable var job: Swarm
  @State private var category = ""
  @State private var tags = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      HStack {
        ForEach(TorrentTab.allCases, id: \.self) { tab in
          let active = shell.inspector == tab
          Button {
            shell.inspector = tab
          } label: {
            Text(tab.rawValue).font(Theme.font(13, active ? .semibold : .medium))
              .lineLimit(1).padding(.horizontal, 10).frame(height: 32)
              .foregroundStyle(active ? Theme.gold : Theme.muted)
              .background(
                active ? Theme.highlight : Color.clear, in: RoundedRectangle(cornerRadius: 8)
              )
              .contentShape(Rectangle())
          }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
        }
        Spacer()
        if job.active || job.pendingStart {
          Button("Pause") { shell.pauseSelected() }.buttonStyle(WarmButton())
        } else if job.ended {
          Button("Retry") { reconnect() }.buttonStyle(WarmButton(primary: true))
        } else if job.dormant && job.state == "Complete" {
          Button("Recheck") { reconnect() }.buttonStyle(WarmButton())
        } else {
          Button(job.dormant || job.state == "Paused" ? "Resume" : "Start") {
            shell.startSelected()
          }.buttonStyle(WarmButton(primary: true)).disabled(!job.canStart)
        }
      }
      Rule()
      if job.row.failed {
        Label(job.state, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.error)
          .lineLimit(2).textSelection(.enabled)
      }
      switch shell.inspector {
      case .general: summary
      case .content: content
      case .trackers: trackers
      case .limits: limits
      case .labels: labels
      }
    }.padding(.horizontal, 18).padding(.vertical, 12)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .font(Theme.font()).foregroundStyle(Theme.text).tint(Theme.accent)
      .background(Theme.sidebar).buttonStyle(WarmButton())
      .onAppear {
        category = job.category
        tags = job.tags.joined(separator: ", ")
      }
  }
  private func reconnect() {
    do { try shell.resumeSession(job, start: false) } catch {
      shell.desk?.warning =
        "Re-add the original torrent or magnet in the same folder and check Keychain access."
    }
  }
  private func metric(_ title: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title).font(Theme.font(12)).foregroundStyle(Theme.muted)
      Text(value).font(Theme.font(14, .semibold)).monospacedDigit().lineLimit(1)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
  private var summary: some View {
    let row = job.row
    return ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        HStack {
          Image(systemName: row.displayStatus.symbol).foregroundStyle(row.statusTint)
          Text(job.title).font(Theme.font(15, .semibold)).lineLimit(1)
            .truncationMode(.middle).textSelection(.enabled)
          Spacer()
          Text(row.label).foregroundStyle(row.statusTint)
          Text(bytesLabel(job.done) + " / " + bytesLabel(job.expected))
        }
        HStack(spacing: 16) {
          TorrentMeter(row: row).frame(maxWidth: 122)
          Rule(vertical: true).frame(height: 33)
          metric("Down / Up", torrentRate(row.down) + " / " + torrentRate(row.up))
          metric("Received", bytesLabel(job.received))
          metric("Uploaded", bytesLabel(job.uploaded))
          metric("Seeds / Peers", "\(row.seeds) / \(row.peers)")
          metric("Added", job.added.formatted(date: .abbreviated, time: .shortened))
            .frame(minWidth: 165)
        }
        HStack {
          Image(systemName: "folder").foregroundStyle(Theme.gold)
          Text(job.folder.path).lineLimit(1).truncationMode(.middle)
            .textSelection(.enabled).foregroundStyle(Theme.muted)
          Spacer()
          Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([job.folder]) }
        }
      }.padding(.horizontal, 4).padding(.top, 3)
    }
  }
  private var content: some View {
    VStack(alignment: .leading, spacing: 6) {
      if job.files.isEmpty {
        if job.dormant {
          HStack {
            Text("Previous session · Reconnect to verify files and load metadata.")
            Button("Reconnect") { reconnect() }
          }
        } else if !job.ended {
          HStack {
            ProgressView().controlSize(.small)
            Text("Loading torrent metadata…")
            Spacer()
            Button("Cancel") { shell.removeSelected() }
          }
        }
        Spacer()
      } else {
        HStack {
          Text("\(job.selected.count) of \(job.files.count) files · " + bytesLabel(job.expected))
            .font(Theme.font(13, .semibold))
          if job.active { Text("Pause to edit selection").foregroundStyle(Theme.muted) }
          Spacer()
          Button("All") { job.selected = Set(job.files.map(\.id)) }.disabled(job.active)
          Button("None") { job.selected = [] }.disabled(job.active)
        }
        Rule()
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(job.files) { file in
              HStack {
                Toggle(
                  file.name,
                  isOn: Binding(
                    get: { job.selected.contains(file.id) },
                    set: { on in
                      if on { job.selected.insert(file.id) } else { job.selected.remove(file.id) }
                    })
                ).toggleStyle(.checkbox).lineLimit(1).truncationMode(.middle).help(file.name)
                  .disabled(job.active)
                Spacer()
                Text(bytesLabel(file.size)).monospacedDigit()
              }.padding(.horizontal, 7).frame(height: 32)
                .background(
                  job.selected.contains(file.id) ? Theme.highlight.opacity(0.45) : Color.clear,
                  in: RoundedRectangle(cornerRadius: 6))
            }
          }
        }
      }
    }
  }
  private var trackers: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        Text("Tracker hosts").font(Theme.font(15, .semibold))
        if job.dormant {
          Button("Reconnect to load trackers") { reconnect() }
        } else if job.trackers.isEmpty {
          Text("No tracker hosts reported.").foregroundStyle(Theme.muted)
        }
        ForEach(job.trackers, id: \.self) { host in
          Label(host, systemImage: "network").textSelection(.enabled)
        }
      }.frame(maxWidth: .infinity, alignment: .leading)
    }
  }
  private var limits: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        HStack {
          Text("Download")
          TextField("Download", value: $job.download, format: .number).textFieldStyle(.plain)
            .modifier(InputSurface()).frame(width: 105)
          Text("Upload")
          TextField("Upload", value: $job.upload, format: .number).textFieldStyle(.plain).modifier(
            InputSurface()
          ).frame(width: 105)
          Text("KiB/s · 0 unlimited").foregroundStyle(Theme.muted)
        }
        HStack {
          Toggle("Keep seeding after completion", isOn: $job.seed)
          Spacer()
          Button("Apply") {
            job.upload = max(0, min(1_000_000, job.upload))
            job.download = max(0, min(1_000_000, job.download))
            if job.active { job.send("limits") }
            shell.saveTorrents()
          }.buttonStyle(WarmButton(primary: true))
        }
        Text(
          "Peers can see your IP and receive pieces while downloading. Seeding after completion resets to off at launch."
        ).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
      }.padding(5)
    }
  }
  private var labels: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 10) {
        LabeledContent("Category") {
          TextField("Uncategorized", text: $category).textFieldStyle(.plain).modifier(
            InputSurface()
          ).frame(maxWidth: 400)
        }
        LabeledContent("Tags") {
          TextField("Separate tags with commas", text: $tags).textFieldStyle(.plain).modifier(
            InputSurface()
          ).frame(maxWidth: 400)
        }
        Button("Save labels") {
          job.setLabels(category, tags: tags)
          shell.saveTorrents()
          category = job.category
          tags = job.tags.joined(separator: ", ")
        }.buttonStyle(WarmButton(primary: true))
      }.padding(5)
    }
  }
}
