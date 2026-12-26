import Foundation
import GrabbitEngine
import GrabbitSystem

public enum Lane: String, Codable, CaseIterable, Sendable {
  case urgent = "Priority"
  case regular = "Standard"
  case timed = "Scheduled"
  case later = "Low priority"
  var rank: Int { Self.allCases.firstIndex(of: self) ?? 1 }
}
public struct WindowPlan: Codable, Equatable, Sendable {
  public var enabled = false
  public var begin = 0
  public var end = 420
  public var days = Set(1...7)
  public init() {}
  public func permits(_ date: Date = Date(), calendar: Calendar = .current) -> Bool {
    guard enabled else { return false }
    let minute =
      calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
    let day = calendar.component(.weekday, from: date)
    if begin < end { return days.contains(day) && (begin..<end).contains(minute) }
    if minute >= begin { return days.contains(day) }
    return minute < end && days.contains(day == 1 ? 7 : day - 1)
  }
}
public struct Candidate: Identifiable, Sendable {
  public var id: UUID { item.id }
  public let item: Item
  public let reason: String
  public let size: Int64
  public var url: URL { item.stage == .complete ? item.file : item.part }
}
public enum Cleaner {
  private static func digest(_ url: URL, identity: String?) -> Data? {
    guard let identity, fileIdentity(url) == identity,
      let handle = try? FileHandle(forReadingFrom: url)
    else { return nil }
    defer { try? handle.close() }
    var bytes = [UInt8](repeating: 0, count: 32)
    guard gb_digest(handle.fileDescriptor, 0, &bytes) == 1, fileIdentity(url) == identity else {
      return nil
    }
    return Data(bytes)
  }
  public static func scan(_ items: [Item], now: Date = Date()) -> [Candidate] {
    var rows = [Candidate]()
    var groups = [Int64: [Item]]()
    for row in items where !row.stage.busy {
      let done = row.stage == .complete
      let url = done ? row.file : row.part
      guard let identity = row.identity, fileIdentity(url) == identity,
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
        let size = (attrs[.size] as? NSNumber)?.int64Value
      else { continue }
      if done {
        groups[size, default: []].append(row)
      } else if row.media == nil {
        rows.append(Candidate(item: row, reason: "Incomplete", size: size))
      }
    }
    for (size, group) in groups {
      var hashes = Set<Data>()
      for row in group.sorted(by: { $0.modified > $1.modified }) {
        if Task.isCancelled { return [] }
        let age = now.timeIntervalSince(row.modified)
        if group.count > 1, let hash = digest(row.file, identity: row.identity),
          !hashes.insert(hash).inserted
        {
          rows.append(Candidate(item: row, reason: "Duplicate · SHA-256", size: size))
        } else if age >= 90 * 86400 {
          rows.append(Candidate(item: row, reason: "90+ days old", size: size))
        }
      }
    }
    return rows.sorted { $0.size > $1.size }
  }
}
