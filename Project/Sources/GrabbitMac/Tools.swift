import AppKit
import GrabbitDesk
import ServiceManagement
import SwiftUI
import UserNotifications

enum Tool: String, Identifiable, CaseIterable {
  case torrents = "Torrents"
  case queues = "Queues"
  case schedule = "Schedule"
  case options = "Options"
  case cleaner = "Disk Cleaner"
  case speed = "Speed Test"
  case browser = "Browsers"
  var id: String { rawValue }
  var icon: String {
    switch self {
    case .torrents: "arrow.down.circle"
    case .queues: "square.stack.3d.up"
    case .schedule: "calendar"
    case .options: "gearshape"
    case .cleaner: "externaldrive"
    case .speed: "speedometer"
    case .browser: "globe"
    }
  }
}
struct ToolPanel: View {
  let tool: Tool
  let shell: Shell
  let desk: Desk
  var body: some View {
    VStack(alignment: .leading, spacing: 13) {
      HStack {
        Label(tool == .torrents ? "Add torrent" : tool.rawValue, systemImage: tool.icon).font(
          Theme.font(19, .semibold)
        )
        .foregroundStyle(Theme.gold)
        Spacer()
        Button(tool == .torrents ? "Cancel" : "Done") { shell.panel = nil }.buttonStyle(
          WarmButton()
        ).keyboardShortcut(
          .cancelAction)
      }
      Rule()
      switch tool {
      case .options: OptionsPanel(shell: shell, desk: desk)
      case .queues: QueuePanel(desk: desk)
      case .schedule: SchedulePanel(desk: desk)
      case .cleaner: CleanerPanel(desk: desk)
      case .speed: SpeedPanel()
      case .torrents: TorrentsPanel(shell: shell)
      case .browser:
        BrowserSetup()
      }
    }.padding(24).frame(width: 640).font(Theme.font(14)).foregroundStyle(Theme.text)
      .background(Theme.sidebar).tint(Theme.accent).preferredColorScheme(.dark)
  }
}
struct QueuePanel: View {
  @Bindable var desk: Desk
  @State private var target: Lane = .regular
  @State private var limit = 0
  var body: some View {
    Picker("New downloads", selection: $desk.startLane) {
      ForEach(Lane.allCases, id: \.self) { lane in Text(lane.rawValue).tag(lane) }
    }.onChange(of: desk.startLane) { _, lane in
      UserDefaults.standard.set(lane.rawValue, forKey: "newLane")
    }
    Text("Priority runs first. Scheduled jobs wait for their window. Running jobs keep their slot.")
      .foregroundStyle(Theme.muted)
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 6) {
        ForEach(desk.items.filter { $0.stage != .complete }) { item in
          HStack {
            Toggle(
              item.name,
              isOn: Binding(
                get: { desk.selected.contains(item.id) },
                set: { on in
                  if on { desk.selected.insert(item.id) } else { desk.selected.remove(item.id) }
                })
            ).lineLimit(1)
            Spacer()
            Text((item.lane ?? .regular).rawValue).foregroundStyle(Theme.gold)
            Text(item.stage.rawValue)
          }.padding(7)
        }
      }
    }.frame(height: 180).background(Theme.field, in: RoundedRectangle(cornerRadius: 9))
    Picker("Move selected to", selection: $target) {
      ForEach(Lane.allCases, id: \.self) { lane in Text(lane.rawValue).tag(lane) }
    }
    HStack {
      Text("Direct file limit · KiB/s")
      TextField("Unlimited", value: $limit, format: .number).frame(width: 85)
      Spacer()
      Button("Apply") { desk.assign(desk.selected, lane: target, limitKB: limit) }
      Button("Resume") { desk.resume(desk.selected) }
      Button("Stop") { desk.pause(desk.selected) }
    }.disabled(desk.selected.isEmpty)
    Text("0 means unlimited. Rate changes apply on the next start or resume.").font(Theme.font(12))
  }
}
struct SchedulePanel: View {
  let desk: Desk
  @State private var plan = WindowPlan()
  @State private var message = ""
  func clock(_ path: WritableKeyPath<WindowPlan, Int>) -> Binding<Date> {
    Binding(
      get: {
        Calendar.current.date(
          bySettingHour: plan[keyPath: path] / 60, minute: plan[keyPath: path] % 60, second: 0,
          of: Date()) ?? Date()
      },
      set: { date in
        plan[keyPath: path] =
          Calendar.current.component(.hour, from: date) * 60
          + Calendar.current.component(.minute, from: date)
      })
  }
  var body: some View {
    Toggle("Run the Scheduled queue during this window", isOn: $plan.enabled)
    HStack {
      DatePicker("Start", selection: clock(\.begin), displayedComponents: .hourAndMinute)
      Spacer()
      DatePicker("Stop", selection: clock(\.end), displayedComponents: .hourAndMinute)
    }
    HStack {
      ForEach(1...7, id: \.self) { day in
        Toggle(
          Calendar.current.shortWeekdaySymbols[day - 1],
          isOn: Binding(
            get: { plan.days.contains(day) },
            set: { on in
              if on { plan.days.insert(day) } else { plan.days.remove(day) }
            })
        ).toggleStyle(.button)
      }
    }
    Text(
      "Pick start days in local time. Equal times mean 24 hours. Leave Grabbit open and your Mac awake. Stop disarms a job until you resume it. Stopping a video loses partial streams."
    ).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
    HStack {
      Text(message)
      Spacer()
      Button("Save schedule") {
        desk.plan = plan
        UserDefaults.standard.set(try? JSONEncoder().encode(plan), forKey: "windowPlan")
        desk.tick()
        message = plan.permits() ? "Window open" : "Window closed"
      }.buttonStyle(WarmButton(primary: true)).disabled(plan.enabled && plan.days.isEmpty)
    }
    .onAppear { plan = desk.plan }
  }
}
struct OptionsPanel: View {
  let shell: Shell
  let desk: Desk
  @AppStorage("parallel") var count = 3
  @AppStorage("connections") var connections = 8
  @AppStorage("globalKB") var globalKB = 0
  @AppStorage("awake") var awake = true
  @AppStorage("clipboard") var clipboard = false
  @AppStorage("notifications") var notifications = false
  @AppStorage("after") var action = "Nothing"
  @State private var launch = SMAppService.mainApp.status == .enabled
  @State private var error = ""
  var body: some View {
    HStack {
      Text(shell.folder.path).lineLimit(1).truncationMode(.middle)
      Spacer()
      Button("Save folder…") { if let f = shell.pickFolder(shell.folder) { shell.remember(f) } }
    }
    Stepper("Simultaneous files and videos   \(count)", value: $count, in: 1...16).onChange(
      of: count
    ) { _, n in desk.capacity(n) }
    Stepper("Connections per direct file   \(connections)", value: $connections, in: 1...16)
    HStack {
      Text("Direct file total · KiB/s")
      TextField("Unlimited", value: $globalKB, format: .number).frame(width: 90)
      Text("0 unlimited · takes effect after relaunch").foregroundStyle(Theme.muted)
    }
    Toggle("Prevent idle sleep for direct downloads", isOn: $awake).onChange(of: awake) { _, v in
      desk.keepAwake = v
    }
    Toggle("Suggest copied links when Grabbit becomes active", isOn: $clipboard)
    Toggle("Show completion notifications", isOn: $notifications).onChange(of: notifications) {
      _, on in
      if on {
        Task {
          let allowed =
            (try? await UNUserNotificationCenter.current().requestAuthorization(options: [
              .alert, .sound,
            ])) ?? false
          if !allowed {
            notifications = false
            error = "Allow notifications in System Settings."
          }
        }
      }
    }
    Toggle(
      "Launch at login",
      isOn: Binding(
        get: { launch },
        set: { on in
          Task {
            do {
              if on {
                try SMAppService.mainApp.register()
              } else {
                try await SMAppService.mainApp.unregister()
              }
              launch = SMAppService.mainApp.status == .enabled
              if SMAppService.mainApp.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
              }
            } catch { self.error = "Check Login Items in System Settings." }
          }
        }))
    Picker("After file and video queues finish", selection: $action) {
      ForEach(["Nothing", "Open folder", "Quit", "Sleep"], id: \.self) { Text($0).tag($0) }
    }
    Text("Quit and Sleep are skipped while torrents are running.").font(Theme.font(12))
      .foregroundStyle(Theme.muted)
    if !error.isEmpty { Text(error).foregroundStyle(Theme.error) }
  }
}
struct CleanerPanel: View {
  let desk: Desk
  @State private var rows = [Candidate]()
  @State private var selected = Set<UUID>()
  @State private var scanning = true
  @State private var error = ""
  @State private var nonce = 0
  var body: some View {
    Text(
      "Grabbit history only. Duplicates match by SHA-256. Review each path before moving files to Trash."
    ).foregroundStyle(Theme.muted)
    if scanning {
      ProgressView("Checking files…")
    } else if rows.isEmpty {
      Text("No cleanup candidates found.")
    }
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 10) {
        ForEach(rows) { row in
          HStack {
            Toggle(
              isOn: Binding(
                get: { selected.contains(row.id) },
                set: { yes in
                  if yes { selected.insert(row.id) } else { selected.remove(row.id) }
                })
            ) {
              VStack(alignment: .leading) {
                Text(row.item.name).lineLimit(1)
                Text(row.reason + " · " + bytesLabel(row.size)).foregroundStyle(Theme.gold)
                Text(row.url.path).lineLimit(1).truncationMode(.middle).help(row.url.path)
              }
            }
            Spacer()
            Button("Reveal") { NSWorkspace.shared.activateFileViewerSelecting([row.url]) }
          }
        }
      }
    }.frame(height: 235)
    Text(error).foregroundStyle(Theme.error)
    HStack {
      Button("Rescan") { nonce += 1 }
      Spacer()
      Text(bytesLabel(rows.filter { selected.contains($0.id) }.reduce(Int64(0)) { $0 + $1.size }))
      Button("Move to Trash…") { confirm() }.disabled(selected.isEmpty || scanning)
    }.task(id: nonce) {
      scanning = true
      selected = []
      let snapshot = desk.items
      let found = await Task.detached(priority: .utility) { Cleaner.scan(snapshot) }.value
      if !Task.isCancelled {
        rows = found
        scanning = false
      }
    }
  }
  private func confirm() {
    let ids = selected
    let alert = NSAlert()
    alert.messageText = "Move \(ids.count) selected files to Trash?"
    alert.informativeText =
      "Grabbit will also forget these records. Partial downloads cannot be resumed."
    alert.addButton(withTitle: "Cancel")
    alert.addButton(withTitle: "Move to Trash")
    if alert.runModal() == .alertSecondButtonReturn {
      guard
        rows.filter({ ids.contains($0.id) }).allSatisfy({ r in
          desk.items.contains(r.item) && fileIdentity(r.url) == r.item.identity
        })
      else {
        error = "Files changed. Rescan first."
        return
      }
      scanning = true
      Task {
        do {
          try await desk.remove(ids, trash: true)
          error = ""
        } catch { self.error = readable(error) }
        nonce += 1
      }
    }
  }
}
struct SpeedPanel: View {
  @State private var running = false
  @State private var result = ""
  var body: some View {
    Text(
      "Run Apple’s networkQuality test for download and upload. This uses internet data and may slow active transfers."
    ).foregroundStyle(Theme.muted)
    if running { ProgressView("Measuring your connection…") }
    if !result.isEmpty {
      Text(result).textSelection(.enabled).font(.system(.body, design: .monospaced))
    }
    Button("Run test") {
      running = true
      result = ""
      Task {
        result = await Task.detached(priority: .utility) { () -> String in
          let p = Process()
          let pipe = Pipe()
          p.executableURL = URL(fileURLWithPath: "/usr/bin/networkQuality")
          p.arguments = ["-s"]
          p.standardOutput = pipe
          p.standardError = FileHandle.nullDevice
          do {
            try p.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            if p.terminationStatus == 0 {
              return String(decoding: data.prefix(1500), as: UTF8.self)
            }
          } catch {}
          return "Test failed. Check your internet connection and retry."
        }.value
        running = false
      }
    }.buttonStyle(WarmButton(primary: true)).disabled(running)
  }
}
