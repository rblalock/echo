import Foundation
import Network
import Synchronization

/// An HTTP server on 127.0.0.1 for the updater's own requests: each path gets the answer given for it, and every path
/// asked is recorded. An answer may send only part of the body it announces and hold the connection open, so a client
/// that stops it early is told apart from one that read it all.
final class LocalServer: Sendable {
  /// One path's answer.
  struct Answer: Sendable {
    /// The status, such as 200 or 302.
    var status = 200
    /// Header lines besides the length.
    var headers: [String: String] = [:]
    /// The body sent.
    var body = Data()
    /// The length announced, when it is more than is sent.
    var announced: Int?
  }

  // What the connections' handlers share with the server.
  private final class Seen: Sendable {
    let paths = Mutex<[String]>([])
    let connections = Mutex<[NWConnection]>([])
  }

  private let listener: NWListener
  private let seen = Seen()
  /// The port it listens on.
  let port: UInt16

  /// Starts listening on a free port.
  ///
  /// - Parameter answers: The answer for each path.
  /// - Throws: Why it couldn't listen.
  init(_ answers: [String: Answer]) async throws {
    let parameters = NWParameters.tcp
    parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
    let listener = try NWListener(using: parameters)
    let seen = seen
    listener.newConnectionHandler = { connection in
      seen.connections.withLock { $0.append(connection) }
      connection.start(queue: .global())
      Self.serve(connection, answers: answers) { path in seen.paths.withLock { $0.append(path) } }
    }
    let (states, report) = AsyncStream<NWListener.State>.makeStream()
    listener.stateUpdateHandler = { report.yield($0) }
    listener.start(queue: .global())
    for await state in states {
      if case .ready = state { break }
      if case .failed(let error) = state { throw error }
    }
    guard let port = listener.port?.rawValue else { throw URLError(.cannotConnectToHost) }
    self.listener = listener
    self.port = port
  }

  deinit {
    listener.cancel()
    seen.connections.withLock { connections in
      for connection in connections {
        connection.cancel()
      }
    }
  }

  /// The address of `path` on this server.
  func url(_ path: String) throws -> URL {
    guard let url = URL(string: "http://127.0.0.1:\(port)\(path)") else { throw URLError(.badURL) }
    return url
  }

  /// The paths asked so far, in order.
  var paths: [String] {
    seen.paths.withLock { $0 }
  }

  private static func serve(
    _ connection: NWConnection,
    answers: [String: Answer],
    received: Data = Data(),
    asked: @escaping @Sendable (String) -> Void
  ) {
    connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { data, _, done, error in
      let request = received + (data ?? Data())
      guard let end = request.range(of: Data("\r\n\r\n".utf8)) else {
        if done || error != nil {
          connection.cancel()
        } else {
          serve(connection, answers: answers, received: request, asked: asked)
        }
        return
      }
      let head = String(decoding: request[..<end.lowerBound], as: UTF8.self)
      // The request line: the method, the path, the version.
      let words = head.split(separator: " ")
      let path = words.count > 1 ? String(words[1]) : "/"
      asked(path)
      let answer = answers[path] ?? Answer(status: 404)
      var lines = ["HTTP/1.1 \(answer.status) Answer", "Content-Length: \(answer.announced ?? answer.body.count)"]
      lines += answer.headers.map { "\($0.key): \($0.value)" }
      let response = Data((lines.joined(separator: "\r\n") + "\r\n\r\n").utf8) + answer.body
      connection.send(
        content: response,
        completion: .contentProcessed { _ in
          // One that announced more than it sent stays open, for the client to give up on.
          if answer.announced == nil {
            connection.cancel()
          }
        }
      )
    }
  }
}
