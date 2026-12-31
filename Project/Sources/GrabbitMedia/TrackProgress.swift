import Foundation
import GrabbitEngine

// Each child reports cumulative bytes. Serialize both updates and delivery so a late
// callback cannot overwrite a newer aggregate or double-count a fragment retry.
final class TrackProgress: @unchecked Sendable {
  private let lock = NSLock()
  private var counts: [Int64]
  private var rates: [Double]
  private var lengths: [Int64?]
  private var finished: [Bool]
  private let send: ProgressSink
  init(lengths: [Int64?], send: @escaping ProgressSink) {
    self.lengths = lengths
    self.send = send
    counts = Array(repeating: 0, count: lengths.count)
    rates = Array(repeating: 0, count: lengths.count)
    finished = Array(repeating: false, count: lengths.count)
  }
  func update(
    _ index: Int, bytes: Int64, speed: Double = 0, total: Int64? = nil, done: Bool = false
  ) {
    lock.withLock {
      guard bytes >= 0, bytes <= Int64.max / 4, !finished[index] else { return }
      counts[index] = max(counts[index], bytes)
      rates[index] = !done && speed.isFinite ? max(0, speed) : 0
      if let total, total >= bytes, total > 0, total <= Int64.max / 4 { lengths[index] = total }
      if done {
        finished[index] = true
        lengths[index] = bytes
      }
      let received = counts.reduce(0, +)
      let known = lengths.compactMap { $0 }
      let target = known.reduce(0, +)
      var detail: String?
      if finished.count == 2 {
        switch (finished[0], finished[1]) {
        case (false, false): detail = "Video + audio"
        case (true, false): detail = "Finishing audio"
        case (false, true): detail = "Finishing video"
        default: detail = "Preparing MP4"
        }
      }
      send(
        ProgressEvent(
          phase: .downloading, bytes: received,
          total: known.count == counts.count && target >= received ? target : nil,
          bytesPerSecond: rates.reduce(0, +), detail: detail))
    }
  }
}
