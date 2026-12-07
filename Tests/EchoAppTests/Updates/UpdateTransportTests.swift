import Foundation
import Synchronization
import Testing

@testable import EchoApp

// Against a server on this Mac: the requests go through the sessions and delegates Echo ships with.
struct UpdateTransportTests {
  @Test("a redirect comes back as itself, and the address it names is never asked", .timeLimit(.minutes(1)))
  func refusesRedirects() async throws {
    let server = try await LocalServer(["/feed": .init(status: 302, headers: ["Location": "/elsewhere"])])
    let (_, response) = try await UpdateTransport.live()
      .fetch(try server.url("/feed"), 1024)
    #expect((response as? HTTPURLResponse)?.statusCode == 302)
    #expect(server.paths == ["/feed"])
  }

  @Test("a request that brings more than its limit is stopped as the bytes come", .timeLimit(.minutes(1)))
  func stopsPastItsLimit() async throws {
    let sent = Data(repeating: 7, count: 64 * 1024)
    // The rest of the body never comes: only stopping the request ends it.
    let server = try await LocalServer(["/feed": .init(body: sent, announced: sent.count * 16)])
    let stopped = await #expect(throws: URLError.self) {
      try await UpdateTransport.live()
        .fetch(try server.url("/feed"), 1024)
    }
    // Cancelled, not timed out: the limit stopped it.
    #expect(stopped?.code == .cancelled)
  }

  @Test("a download reports the bytes received as they come", .timeLimit(.minutes(1)))
  func reportsBytes() async throws {
    let body = Data(repeating: 7, count: 64 * 1024)
    let server = try await LocalServer(["/image": .init(body: body)])
    let counts = Mutex<[Int64]>([])
    let (file, _) = try await UpdateTransport.live()
      .download(try server.url("/image"), Int64(body.count)) { count in counts.withLock { $0.append(count) } }
    defer { try? FileManager.default.removeItem(at: file) }
    #expect(counts.withLock { $0.last } == Int64(body.count))
  }
}
