import AppKit
import SwiftUI

extension Color {
  init(rgb: Int) {
    self.init(
      .sRGB, red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255,
      blue: Double(rgb & 255) / 255)
  }
}
enum Theme {
  static let window = Color(rgb: 0x1F1611)
  static let sidebar = Color(rgb: 0x211711)
  static let field = Color(rgb: 0x3A281E)
  static let highlight = Color(rgb: 0x362419)
  static let text = Color(rgb: 0xF8EBDF)
  static let muted = Color(rgb: 0xC6AEA0)
  static let accent = Color(rgb: 0xE8955A)
  static let gold = Color(rgb: 0xF5C080)
  static let orange = Color(rgb: 0xF0985C)
  static let deepOrange = Color(rgb: 0xE26532)
  static let success = Color(rgb: 0xBDCF88)
  static let error = Color(rgb: 0xFF9886)
  static let resolution = Color(rgb: 0x373919)
  static let track = Color(rgb: 0x35261D)
  static let line = Color(rgb: 0x493329)
  static let stroke = Color.white.opacity(0.075)
  static let primary = LinearGradient(
    colors: [gold, orange], startPoint: .leading, endPoint: .trailing)
  static let fill = LinearGradient(
    colors: [gold, deepOrange], startPoint: .leading, endPoint: .trailing)
  static let selected = LinearGradient(
    colors: [Color(rgb: 0x573321), highlight, window], startPoint: .leading, endPoint: .trailing)
  static let radius: CGFloat = 12, rowRadius: CGFloat = 10, sidebarWidth: CGFloat = 222
  static let inset: CGFloat = 16, gap: CGFloat = 10, rowHeight: CGFloat = 59,
    toolbarHeight: CGFloat = 78
  static let small: CGFloat = 11, body: CGFloat = 13, label: CGFloat = 14, heading: CGFloat = 18
  static func font(_ size: CGFloat = body, _ weight: Font.Weight = .medium) -> Font {
    .custom("Urbanist", fixedSize: size).weight(weight)
  }
}
struct Rule: View {
  var vertical = false
  var body: some View {
    Rectangle().fill(Theme.line).frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
  }
}
struct Mark: View {
  var size: CGFloat = 26
  var body: some View {
    ZStack {
      Circle().trim(from: 0.04, to: 0.46).stroke(
        Theme.primary, style: StrokeStyle(lineWidth: size * 0.13, lineCap: .round))
      Image(systemName: "arrow.down").font(.system(size: size * 0.6, weight: .bold))
        .foregroundStyle(Theme.primary).offset(y: -size * 0.11)
      ForEach(0..<3, id: \.self) { i in
        Circle().fill(Theme.orange).frame(width: size * 0.085).offset(
          x: -size * 0.46, y: -size * 0.1
        )
        .rotationEffect(.degrees(Double(i) * 20))
      }
    }.frame(width: size, height: size).accessibilityHidden(true)
  }
}
struct WarmButton: ButtonStyle {
  var primary = false
  @Environment(\.isEnabled) private var enabled
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(Theme.font(Theme.body, .semibold))
      .padding(.horizontal, 15).frame(minHeight: 33).foregroundStyle(
        primary ? Theme.window : Theme.text
      )
      .background {
        if primary {
          RoundedRectangle(cornerRadius: Theme.rowRadius).fill(Theme.primary)
        } else {
          RoundedRectangle(cornerRadius: Theme.rowRadius).fill(Theme.field)
        }
      }
      .opacity(enabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
  }
}
struct ToolbarAction: View {
  let title: String
  let icon: String
  var tint = Theme.text
  let action: () -> Void
  @State private var hover = false
  var body: some View {
    Button(action: action) {
      VStack(spacing: 6) {
        Image(systemName: icon).font(.system(size: 17, weight: .regular)).foregroundStyle(tint)
          .frame(height: 20)
        Text(title).font(Theme.font(Theme.small + 1)).lineLimit(1).minimumScaleFactor(0.8)
      }.frame(minWidth: 44, maxWidth: .infinity, minHeight: 56)
        .background(
          hover ? Theme.field : .clear, in: RoundedRectangle(cornerRadius: Theme.rowRadius)
        )
        .contentShape(Rectangle())
    }.buttonStyle(.plain).onHover { hover = $0 }.help(title).accessibilityLabel(title)
  }
}
struct InputSurface: ViewModifier {
  func body(content: Content) -> some View {
    content.padding(.horizontal, 12).frame(height: 40)
      .background(Theme.field, in: RoundedRectangle(cornerRadius: Theme.radius))
      .overlay { RoundedRectangle(cornerRadius: Theme.radius).stroke(Theme.stroke) }
  }
}
func bytesLabel(_ n: Int64?) -> String {
  guard let n else { return "Unknown" }
  if n == 0 { return "0 B" }
  return ByteCountFormatter.string(fromByteCount: n, countStyle: .file)
}
func etaLabel(_ n: Int?) -> String {
  guard let n else { return "" }
  if n >= 3600 { return "\(n/3600) hr \((n%3600)/60) min" }
  if n >= 60 { return "\(n/60) min \(n%60) sec" }
  return "\(n) sec"
}
