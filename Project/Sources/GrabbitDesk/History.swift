import Foundation
import GRDB
import GrabbitEngine

public protocol LinkVault: Sendable {
  func save(_ source: Source, id: UUID) throws
  func load(_ id: UUID) throws -> Source
  func remove(_ id: UUID) throws
}

// Store only display metadata here. The link, including query strings, lives in Keychain.
final class History: Sendable {
  let db: DatabaseQueue
  init(_ root: URL) throws {
    try FileManager.default.createDirectory(
      at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    db = try DatabaseQueue(path: root.appendingPathComponent("history.sqlite").path)
    var migrations = DatabaseMigrator()
    migrations.registerMigration("desktop-v1") { db in
      try db.execute(
        sql:
          "CREATE TABLE history (position INTEGER PRIMARY KEY, id TEXT UNIQUE NOT NULL, item BLOB NOT NULL)"
      )
    }
    try migrations.migrate(db)
  }
  func read() throws -> [Item] {
    try db.read { db in
      try Data.fetchAll(db, sql: "SELECT item FROM history ORDER BY position DESC").map { data in
        var item = try JSONDecoder().decode(Item.self, from: data)
        if item.stage.busy { item.stage = .paused }
        item.rate = 0
        return item
      }
    }
  }
  func put(_ item: Item) throws {
    let encoded = try JSONEncoder().encode(item)
    try db.write { db in
      try db.execute(
        sql:
          "INSERT INTO history(id,item) VALUES (?,?) ON CONFLICT(id) DO UPDATE SET item=excluded.item",
        arguments: [item.id.uuidString, encoded])
    }
  }
  func remove(_ id: UUID) throws {
    try db.write { db in
      try db.execute(sql: "DELETE FROM history WHERE id=?", arguments: [id.uuidString])
    }
  }
}
