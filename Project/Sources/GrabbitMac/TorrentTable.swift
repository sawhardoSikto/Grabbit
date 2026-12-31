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

