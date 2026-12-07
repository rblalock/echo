import Foundation
import Synchronization

/// The delegate of one update request: it refuses every redirect, so the feed and image come only from the address
/// the signed app names, and it follows a download's bytes as they come, stopping one that brings more than it may.
nonisolated final class TaskWatch: NSObject, URLSessionTaskDelegate, Sendable {
  private let limit: Int64
  private let received: (@Sendable (Int64) -> Void)?
  // Kept for the task's life, which keeps this delegate.
  private let observation = Mutex<NSKeyValueObservation?>(nil)

  /// Watches one request.
  ///
  /// - Parameters:
  ///   - limit: The most bytes it may bring.
  ///   - received: Called with the bytes received so far, on no particular thread.
  init(limit: Int64, received: (@Sendable (Int64) -> Void)? = nil) {
    self.limit = limit
    self.received = received
  }

  func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
    let limit = limit
    let received = received
    let watching = task.observe(\.countOfBytesReceived) { task, _ in
      let count = task.countOfBytesReceived
      if count > limit {
        task.cancel()
      } else {
        received?(count)
      }
    }
    observation.withLock { $0 = watching }
  }

  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest,
    completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
}
