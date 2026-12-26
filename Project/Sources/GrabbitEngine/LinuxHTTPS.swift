#if os(Linux)
  import Foundation
  import FoundationNetworking
  import GrabbitSystem

  // All response state belongs to the dedicated synchronous callback queue.
  // The cancelling Swift task only accesses the locked cancellation flag.
  final class LinuxHTTPS: @unchecked Sendable {
    private let lock = NSLock()
    private var stopped = false
    private var cancelled: Bool { lock.withLock { stopped } }
    private var url: URL
    private let probe: Bool
    private let validate: @Sendable (HTTPURLResponse) throws -> Void
    private let receive: @Sendable (Data, @Sendable () -> Bool) throws -> Bool
    private var response: HTTPURLResponse?
    private var status = 0
    private var fields: [String: String] = [:]
    private var failure: (any Error)?
    private var early = false
    private var redirect: URL?
    init(
      _ url: URL, probe: Bool, validate: @escaping @Sendable (HTTPURLResponse) throws -> Void,
      receive: @escaping @Sendable (Data, @Sendable () -> Bool) throws -> Bool
    ) {
      self.url = url
      self.probe = probe
      self.validate = validate
      self.receive = receive
    }
    private func handle(_ kind: Int32, _ buffer: UnsafePointer<UInt8>?, _ n: Int) -> Int32 {
      if cancelled { return 0 }
      guard kind != 2, let buffer else { return 1 }
      do {
        if kind == 1 {
          let line = String(decoding: UnsafeBufferPointer(start: buffer, count: n), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
          if line.hasPrefix("HTTP/") {
            status = Int(line.split(separator: " ").dropFirst().first ?? "") ?? 0
            fields.removeAll()
          } else if line.isEmpty && status >= 200 && response == nil {
            guard
              let http = HTTPURLResponse(
                url: url, statusCode: status, httpVersion: nil, headerFields: fields)
            else {
              throw DownloadError("Invalid HTTPS headers.")
            }
            response = http
            if [301, 302, 303, 307, 308].contains(status) {
              guard let location = http.header("Location"),
                let next = URL(string: location, relativeTo: url)?.absoluteURL,
                Source.valid(next), next.scheme?.lowercased() == "https"
              else {
                throw DownloadError("Unsafe HTTPS redirect.")
              }
              redirect = next
              return 0
            }
            if [408, 425, 429, 500, 502, 503, 504].contains(status) {
              throw Transient(
                message: "HTTP \(status).", retryAfter: retryDelay(http.header("Retry-After")))
            }
            try validate(http)
            if probe {
              early = true
              return 0
            }
          } else if let colon = line.firstIndex(of: ":") {
            let key = String(line[..<colon]).lowercased()
            fields[key] = String(line[line.index(after: colon)...]).trimmingCharacters(
              in: .whitespaces)
          }
        } else {
          guard response != nil else { throw DownloadError("Missing HTTPS headers.") }
          if try !receive(Data(bytes: buffer, count: n), { self.cancelled }) {
            early = true
            return 0
          }
        }
        return 1
      } catch {
        failure = error
        return 0
      }
    }
    private func perform(_ request: URLRequest) throws -> HTTPURLResponse {
      var headers = request.allHTTPHeaderFields ?? [:]
      let ca = ProcessInfo.processInfo.environment["SSL_CERT_FILE"] ?? ""
      for _ in 0...10 {
        if cancelled { throw CancellationError() }
        let lines = headers.map { "\($0.key): \($0.value)" }.joined(separator: "\n")
        let code = gb_https(
          url.absoluteString, lines, ca, Unmanaged.passUnretained(self).toOpaque()
        ) { ctx, kind, ptr, size in
          Unmanaged<LinuxHTTPS>.fromOpaque(ctx!).takeUnretainedValue().handle(kind, ptr, size)
        }
        if cancelled { throw CancellationError() }
        if let failure { throw failure }
        if let next = redirect {
          if next.host?.lowercased() != url.host?.lowercased() || next.port != url.port {
            headers = headers.filter {
              !["authorization", "cookie", "referer"].contains($0.key.lowercased())
            }
          }
          url = next
          redirect = nil
          response = nil
          continue
        }
        if code != 0 && !early {
          if [6, 7, 18, 28, 52, 55, 56, 92].contains(code) {
            throw Transient(message: "HTTPS interrupted (\(code)).")
          }
          throw DownloadError("HTTPS transport error \(code). Check server and TLS trust.")
        }
        guard let response else { throw DownloadError("No HTTPS response.") }
        return response
      }
      throw DownloadError("Too many HTTPS redirects.")
    }
    func run(_ request: URLRequest) async throws -> HTTPURLResponse {
      try await withTaskCancellationHandler {
        try await withCheckedThrowingContinuation { continuation in
          DispatchQueue.global(qos: .utility).async {
            continuation.resume(with: Result { try self.perform(request) })
          }
        }
      } onCancel: {
        self.lock.withLock { self.stopped = true }
      }
    }
  }
#endif
