import Darwin
import Foundation

/// The copies of Echo running from one app bundle, in every account on this Mac. An update throws the old bundle away
/// once it has swapped it out, so a copy still running from it in another account would lose the files it reads as
/// it runs.
nonisolated enum RunningCopies {
  // Kernel paths name a firmlinked folder, such as /Applications, either way.
  private static let dataVolume = "/System/Volumes/Data"
  // PROC_PIDPATHINFO_MAXSIZE, a macro Swift doesn't import.
  private static let pathBytes = Int(MAXPATHLEN) * 4

  /// Whether a process other than this one runs from `bundle`, in any account.
  ///
  /// - Parameter bundle: The app bundle.
  /// - Returns: Whether another process's executable is inside the bundle, or the processes couldn't be listed.
  @concurrent static func others(in bundle: URL) async -> Bool {
    guard let processes = running() else {
      // Not knowing, the bundle is kept: the card's advice to quit Echo in every account is the way on either way.
      Log.updates.error("The running processes couldn't be listed")
      return true
    }
    return runs(from: bundle.resolvingSymlinksInPath(), besides: getpid(), among: processes)
  }

  /// Whether a process other than `own` runs from `bundle`.
  ///
  /// - Parameters:
  ///   - bundle: The app bundle, its links resolved.
  ///   - own: The process left out, this one.
  ///   - processes: Each running process's executable, as the kernel names it.
  /// - Returns: Whether another process's executable is inside the bundle.
  static func runs(from bundle: URL, besides own: pid_t, among processes: [pid_t: String]) -> Bool {
    var folder = bundle.path(percentEncoded: false)
    if !folder.hasSuffix("/") {
      folder += "/"
    }
    let prefixes = [folder, dataVolume + folder]
    return processes.contains { pid, path in
      pid != own && prefixes.contains { path.hasPrefix($0) }
    }
  }

  /// Every process on this Mac, in any account, by its executable.
  ///
  /// - Returns: The executable's path, for each process whose path could be read; nil when they couldn't be listed.
  static func running() -> [pid_t: String]? {
    // A null buffer asks only for the count.
    let count = proc_listallpids(nil, 0)
    guard count > 0 else {
      return nil
    }
    // Room for processes that start between the two calls.
    var pids = [pid_t](repeating: 0, count: Int(count) * 2)
    let filled = pids.withUnsafeMutableBufferPointer { buffer in
      // Unsafe: the kernel writes at most the buffer's size in bytes, during this call.
      unsafe proc_listallpids(buffer.baseAddress, Int32(buffer.count * MemoryLayout<pid_t>.size))
    }
    guard filled > 0 else {
      return nil
    }
    var paths: [pid_t: String] = [:]
    for pid in pids.prefix(Int(filled)) {
      paths[pid] = executable(of: pid)
    }
    return paths
  }

  private static func executable(of pid: pid_t) -> String? {
    var path = [UInt8](repeating: 0, count: pathBytes)
    let length = path.withUnsafeMutableBufferPointer { buffer in
      // Unsafe: the kernel writes at most the buffer's size, during this call.
      unsafe proc_pidpath(pid, buffer.baseAddress, UInt32(buffer.count))
    }
    guard length > 0 else {
      return nil
    }
    return String(decoding: path[..<Int(length)], as: UTF8.self)
  }
}
