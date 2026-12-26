import Foundation

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

@main enum Probe {
  static func main() async throws {
    let args = CommandLine.arguments
    guard args.count == 4, let url = URL(string: args[1]), url.host == "127.0.0.1",
      let count = Int(args[2]), (1...16).contains(count),
      let length = Int(args[3]), (1...16_777_216).contains(length)
    else {
      print("transport-probe http://127.0.0.1:PORT/path workers bytes")
      return
    }
    let config = URLSessionConfiguration.ephemeral
    config.httpMaximumConnectionsPerHost = count
    let session = URLSession(configuration: config)
    defer { session.invalidateAndCancel() }
    try await withThrowingTaskGroup(of: Void.self) { group in
      for i in 0..<count {
        group.addTask {
          let start = length * i / count
          let end = length * (i + 1) / count
          var request = URLRequest(url: url)
          request.setValue("bytes=\(start)-\(end-1)", forHTTPHeaderField: "Range")
          let (data, response) = try await session.data(for: request)
          guard (response as? HTTPURLResponse)?.statusCode == 206, data.count == end - start else {
            throw URLError(.badServerResponse)
          }
        }
      }
      try await group.waitForAll()
    }
  }
}
