import Darwin
import Foundation
import Testing

@testable import EchoApp

struct RunningCopiesTests {
  private let bundle = URL(filePath: "/Applications/Echo.app", directoryHint: .isDirectory)

  @Test("only another process running from inside the installed app counts as a copy in use")
  func copiesInUse() {
    let inside = "/Applications/Echo.app/Contents/MacOS/Echo"
    #expect(RunningCopies.runs(from: bundle, besides: 1, among: [2: inside]))
    #expect(RunningCopies.runs(from: bundle, besides: 1, among: [2: "/System/Volumes/Data" + inside]))
    #expect(!RunningCopies.runs(from: bundle, besides: 2, among: [2: inside]))
    #expect(
      !RunningCopies.runs(from: bundle, besides: 1, among: [2: "/Applications/Echo.app copy/Contents/MacOS/Echo"])
    )
  }

  @Test("the process list names this process by its executable")
  func listsProcesses() throws {
    let own = try #require(RunningCopies.running()?[getpid()])
    let executable = Bundle.main.executableURL?
      .resolvingSymlinksInPath()
    #expect(own == executable?.path(percentEncoded: false))
  }
}
