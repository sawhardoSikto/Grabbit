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

