import Foundation

/// How the new copy and the old one agree that the new one took over, through files in the install's pending folder:
/// the new copy writes that it is launching, then that it is ready; the old one may withdraw the launch first, after
/// which neither write is accepted. Each record names the install, so a stale one from another install never counts.
nonisolated struct UpdateHandshake: Sendable {
  /// The install this handshake belongs to.
  let id: UUID
  /// The install's pending folder.
  let folder: URL

  /// Whether the old copy still waits for this launch.
  var acceptsLaunch: Bool {
    !FileManager.default.fileExists(atPath: file(UpdateFiles.withdrawn).path)
  }

  /// The process that said it is launching, if one did.
  var launchingPID: pid_t? {
    process(in: UpdateFiles.launching)
  }

  /// Whether the process that said it is launching has also said it is ready.
  var acknowledged: Bool {
    launchingPID.map(isReady) ?? false
  }

  /// The new copy, as it starts: it is launching.
  ///
  /// - Parameter pid: Its process.
  /// - Throws: ``UpdateFailure/launch`` when the launch was withdrawn or can't be written.
  func register(pid: pid_t) throws(UpdateFailure) {
    try write(pid: pid, to: UpdateFiles.launching)
    guard acceptsLaunch else { throw .launch }
  }

  /// The new copy, once it has finished launching: it is ready, and owns sharing from now on.
  ///
  /// - Parameter pid: Its process, the one that registered.
  /// - Throws: ``UpdateFailure/launch`` when the launch was withdrawn, another process registered, or it can't be
  ///   written.
  func confirm(pid: pid_t) throws(UpdateFailure) {
    guard acceptsLaunch, launchingPID == pid else { throw .launch }
    try write(pid: pid, to: UpdateFiles.ready)
  }

  /// The old copy gives up on the launch: a copy that registers or confirms from now on is refused.
  ///
  /// - Throws: ``UpdateFailure/restore`` when it can't be written, as a late copy could then still take over.
  func withdraw() throws(UpdateFailure) {
    do {
      try Data()
        .write(to: file(UpdateFiles.withdrawn), options: .atomic)
    } catch { throw .restore }
  }

  /// Whether `pid` said it is ready, and the launch still stands.
  func isReady(_ pid: pid_t) -> Bool {
    process(in: UpdateFiles.ready) == pid && acceptsLaunch
  }

  private func file(_ name: String) -> URL {
    folder.appending(path: name)
  }

  private func process(in name: String) -> pid_t? {
    guard let value = try? String(contentsOf: file(name), encoding: .utf8) else { return nil }
    let fields = value.split(separator: " ")
    guard fields.count == 2, fields[0] == id.uuidString, let pid = pid_t(fields[1]), pid > 0 else { return nil }
    return pid
  }

  private func write(pid: pid_t, to name: String) throws(UpdateFailure) {
    do {
      try Data("\(id.uuidString) \(pid)".utf8)
        .write(to: file(name), options: .atomic)
    } catch { throw .launch }
  }
}
