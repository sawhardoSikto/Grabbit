import Foundation

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

struct Transient: Error {
  let message: String
  var retryAfter: Double = 0
}
func retryDelay(_ value: String?) -> Double {
  guard let value else { return 0 }
  if let seconds = Int(value), seconds >= 0 { return Double(seconds) }
  return max(0, httpDate(value)?.timeIntervalSinceNow ?? 0)
}
func retry<T>(
  attempts: Int, throttle: HostGate, onRetry: @Sendable (Double) -> Void = { _ in },
  body: () async throws -> T
) async throws -> T {
  var attempt = 0
  while true {
    try Task.checkCancellation()
    try await throttle.wait()
    do { return try await body() } catch let e as Transient {
      guard attempt < attempts else { throw DownloadError(e.message + " Retry limit reached.") }
      let jitter = Double.random(in: 0.8...1.2)
      let delay = max(e.retryAfter, min(60, 0.5 * pow(2, Double(attempt))) * jitter)
      if delay > 86400 {
        throw DownloadError("Server requested a long retry delay. Try again later.")
      }
      if e.retryAfter > 0 { await throttle.deferRequests(for: delay) }
      onRetry(delay)
      attempt += 1
      try await Task.sleep(for: .seconds(delay))
    }
  }
}
actor HostGate {
  private var ready = ContinuousClock.now
  func deferRequests(for delay: Double) { ready = max(ready, .now + .seconds(delay)) }
  func wait() async throws {
    while ready > .now { try await Task.sleep(until: ready, clock: .continuous) }
  }
}

func sessionConfig(_ count: Int) -> URLSessionConfiguration {
  let config = URLSessionConfiguration.ephemeral
  config.httpMaximumConnectionsPerHost = count
  config.httpShouldSetCookies = false
  config.httpCookieStorage = nil
  config.urlCredentialStorage = nil
  config.urlCache = nil
  config.timeoutIntervalForResource = 7 * 24 * 3600
  return config
}

// A serial delegate queue owns response, failure and continuation after resume.
// Cancellation from other threads only touches the lock-protected task handle.
private final class HTTPCall: NSObject, URLSessionDataDelegate, @unchecked Sendable {
  let request: URLRequest
  let probe: Bool
  let validate: @Sendable (HTTPURLResponse) throws -> Void
  let receive: @Sendable (Data, @Sendable () -> Bool) throws -> Bool
  private let lock = NSLock()
  private var current: URLSessionDataTask?
  private var cancelled = false
  private var continuation: CheckedContinuation<HTTPURLResponse, any Error>?
  private var response: HTTPURLResponse?
  private var failure: (any Error)?
  private var intentional = false
  private var redirects = 0
  private var owner: URLSession?
  init(
    _ request: URLRequest, probe: Bool,
    validate: @escaping @Sendable (HTTPURLResponse) throws -> Void,
    receive: @escaping @Sendable (Data, @Sendable () -> Bool) throws -> Bool
  ) {
    self.request = request
    self.probe = probe
    self.validate = validate
    self.receive = receive
  }
  private func stop() {
    lock.withLock {
      cancelled = true
      current?.cancel()
    }
  }
  func run() async throws -> HTTPURLResponse {
    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { token in
        continuation = token
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        let session = URLSession(
          configuration: sessionConfig(1), delegate: self, delegateQueue: queue)
        owner = session
        let task = session.dataTask(with: request)
        lock.withLock {
          current = task
          task.resume()
          if cancelled { task.cancel() }
        }
      }
    } onCancel: {
      self.stop()
    }
  }
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest incoming: URLRequest,
    completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) {
    redirects += 1
    guard redirects <= 10, let target = incoming.url, Source.valid(target),
      let original = request.url,
      !(response.url?.scheme?.lowercased() == "https" && target.scheme?.lowercased() != "https")
    else {
      failure = DownloadError("Unsafe redirect or too many redirects.")
      completionHandler(nil)
      return
    }
    var next = request
    next.url = target
    if original.host?.lowercased() != target.host?.lowercased() || original.scheme != target.scheme
      || original.port != target.port
    {
      for key in ["Authorization", "Cookie", "Referer"] {
        next.setValue(nil, forHTTPHeaderField: key)
      }
    }
    completionHandler(next)
  }
  func urlSession(
    _ session: URLSession, dataTask: URLSessionDataTask,
    didReceive raw: URLResponse,
    completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
  ) {
    guard let http = raw as? HTTPURLResponse else {
      failure = DownloadError("Non-HTTP response.")
      completionHandler(.cancel)
      return
    }
    response = http
    do {
      if let failure { throw failure }
      if [408, 425, 429, 500, 502, 503, 504].contains(http.statusCode) {
        throw Transient(
          message: "HTTP \(http.statusCode).", retryAfter: retryDelay(http.header("Retry-After")))
      }
      try validate(http)
      intentional = probe
    } catch { failure = error }
    completionHandler(intentional || failure != nil ? .cancel : .allow)
  }
  func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
    guard failure == nil, !intentional else { return }
    #if os(macOS)
      // Apply backpressure while a single-stream writer waits for disk or a speed budget.
      if request.value(forHTTPHeaderField: "Range") == nil {
        dataTask.suspend()
        defer { dataTask.resume() }
        consume(data, from: dataTask)
        return
      }
    #endif
    consume(data, from: dataTask)
  }
  private func consume(_ data: Data, from dataTask: URLSessionDataTask) {
    do {
      if try !receive(data, { self.lock.withLock { self.cancelled } }) {
        intentional = true
        dataTask.cancel()
      }
    } catch {
      failure = error
      dataTask.cancel()
    }
  }
  func urlSession(
    _ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?
  ) {
    guard let token = continuation else { return }
    continuation = nil
    let aborted = lock.withLock {
      current = nil
      return cancelled
    }
    owner = nil
    session.finishTasksAndInvalidate()
    if aborted {
      token.resume(throwing: CancellationError())
    } else if let failure {
      token.resume(throwing: failure)
    } else if let error, !intentional {
      let code = (error as NSError).code
      if [-1, -1001, -1003, -1004, -1005, -1006, -1009, -1011, -1017].contains(code) {
        token.resume(throwing: Transient(message: "Connection interrupted (\(code))."))
      } else {
        token.resume(
          throwing: DownloadError("Network error \(code). Check the link and TLS connection."))
      }
    } else if let response {
      token.resume(returning: response)
    } else {
      token.resume(throwing: DownloadError("Missing HTTP response."))
    }
  }
}
func fetch(
  _ request: URLRequest, probe: Bool = false,
  validate: @escaping @Sendable (HTTPURLResponse) throws -> Void = { _ in },
  receive: @escaping @Sendable (Data, @Sendable () -> Bool) throws -> Bool = { _, _ in true }
) async throws -> HTTPURLResponse {
  #if os(Linux)
    if let url = request.url, url.scheme?.lowercased() == "https" {
      return try await LinuxHTTPS(url, probe: probe, validate: validate, receive: receive).run(
        request)
    }
  #endif
  return try await HTTPCall(request, probe: probe, validate: validate, receive: receive).run()
}
func inspect(_ source: Source, retries: Int, gate: HostGate) async throws -> Metadata {
  try await retry(attempts: retries, throttle: gate) {
    let req = try source.request(range: "bytes=0-0", validator: nil)
    let response = try await fetch(req, probe: true)
    if [400, 405, 416, 501].contains(response.statusCode)
      && response.header("Content-Range") != "bytes */0"
    {
      return try await fetch(source.request(range: nil, validator: nil), probe: true).metadata()
    }
    return try response.metadata()
  }
}
