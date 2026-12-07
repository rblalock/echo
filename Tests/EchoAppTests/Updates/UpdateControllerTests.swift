import EchoHost
import EchoTestSupport
import Foundation
import Testing

@testable import EchoApp

// One fixed domain, emptied after each test, one test at a time: macOS keeps a file for every domain ever named.
@MainActor
@Suite(.serialized)
final class UpdateControllerTests {
  private typealias Prepare = () async throws(UpdateFailure) -> StagedUpdate
  private typealias Install = (StagedUpdate, UpdateRelease, UpdateSource) async throws(UpdateFailure) -> Void

  private let release = UpdateRelease.fixture()
  // A fixed moment: the controller reads the time only through its clock.
  private let morning = Date(timeIntervalSinceReferenceDate: 1_000_000)
  private nonisolated static let suite = "echo-tests-updates"

  deinit {
    guard let defaults = UserDefaults(suiteName: Self.suite) else { return }
    defaults.persistentDomain(forName: Self.suite)?
      .keys
      .forEach(defaults.removeObject)
    defaults.removePersistentDomain(forName: Self.suite)
  }

  private func staged() throws -> StagedUpdate {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    let app = folder.appending(path: "Echo.app")
    return StagedUpdate(folder: folder, candidate: app, installed: app, previousBuild: "1")
  }

  // A controller over `sessions` whose feed offers `release`, newer than its build, unless `check` says otherwise.
  private func controller(
    _ sessions: FakeSessions,
    preferences: Preferences? = nil,
    check: ((UpdateSource) async throws(UpdateFailure) -> UpdateRelease)? = nil,
    prepare: @escaping Prepare = { throw .invalid },
    install: @escaping Install = { _, _, _ in },
    othersGone: @escaping () async -> Void = {},
    recover: @escaping () async throws(UpdateFailure) -> Bool = { true },
    quit: @escaping () -> Void = {},
    clock: UpdateClock? = nil
  ) throws -> UpdateController {
    let morning = morning
    let release = release
    return UpdateController(
      configuration: .fixture(source: try UpdateSource.fixture()),
      preferences: try preferences ?? self.preferences(),
      gate: sessions.gate,
      steps: UpdateSteps(
        check: check ?? { _ in release },
        prepare: { _, _, _ throws(UpdateFailure) in try await prepare() },
        install: install,
        othersGone: othersGone,
        recover: recover
      ),
      quit: quit,
      clock: clock ?? UpdateClock(now: { morning }, pause: { _ in })
    )
  }

  private func preferences() throws -> Preferences {
    Preferences(try #require(UserDefaults(suiteName: Self.suite)))
  }

  // Checks, and clicks Update on the newer version offered.
  private func update(_ card: UpdateController) async {
    card.check()
    await eventually { card.phase == .available(release) }
    card.primary()
  }

  @Test("checking again after dismissing a failed restore brings back the reinstall instruction")
  func checkAfterFailedRestore() throws {
    let card = try controller(FakeSessions())
    card.recoveryFailed(.restore)
    card.dismiss()
    card.checkWhenOpened()
    #expect(card.phase == .idle)
    card.check()
    #expect(card.phase == .failed(.restore, nil))
  }

  @Test("dismissing while Echo closes for an update opens it again and discards the staged copy")
  func dismissWhileClosing() async throws {
    let staged = try staged()
    let sessions = FakeSessions()
    let (entered, enter) = AsyncStream<Void>.makeStream()
    let (closes, close) = AsyncStream<Void>.makeStream()
    sessions.closing = {
      enter.finish()
      for await _ in closes {}
    }
    let card = try controller(sessions, prepare: { staged })
    await update(card)
    for await _ in entered {}
    card.dismiss()
    close.finish()
    await eventually { sessions.resumes == 1 }
    #expect(card.phase == .idle)
    await eventually { !FileManager.default.fileExists(atPath: staged.folder.path) }
  }

  @Test("quitting waits for a cancelled preparation to release its files")
  func quitDuringPreparation() async throws {
    let staged = try staged()
    let sessions = FakeSessions()
    let (entered, signal) = AsyncStream<Void>.makeStream()
    var preparation: CheckedContinuation<Void, Never>?
    let card = try controller(
      sessions,
      prepare: {
        await withCheckedContinuation {
          preparation = $0
          signal.finish()
        }
        return staged
      }
    )
    await update(card)
    for await _ in entered {}
    let cleanup = try #require(card.prepareToQuit())
    #expect(card.phase == .idle)
    preparation?.resume()
    await cleanup.value
    #expect(sessions.closes == 0)
    #expect(!FileManager.default.fileExists(atPath: staged.folder.path))
  }

  @Test("an install that can't put the previous Echo back still gives the Mac back")
  func failedRestoreResumes() async throws {
    let sessions = FakeSessions()
    let staged = try staged()
    let card = try controller(
      sessions,
      prepare: { staged },
      install: { _, _, _ throws(UpdateFailure) in throw .restore }
    )
    await update(card)
    await eventually { card.phase == .failed(.restore, release) }
    #expect(sessions.resumes == 1)
  }

  @Test("an earlier install's folder left beside Echo neither keeps Echo closed nor stops a later check")
  func unfinishedDoesNotBlock() async throws {
    let sessions = FakeSessions()
    let staged = try staged()
    let card = try controller(
      sessions,
      prepare: { staged },
      install: { _, _, _ throws(UpdateFailure) in throw .unfinished }
    )
    await update(card)
    await eventually { card.phase == .failed(.unfinished, release) }
    #expect(sessions.resumes == 1)
    card.check()
    #expect(card.phase == .checking)
  }

  @Test("an install that fails while Echo quits doesn't give the Mac back: quitting ends sharing for good")
  func noResumeWhileQuitting() async throws {
    let sessions = FakeSessions()
    let (installing, started) = AsyncStream<Void>.makeStream()
    let (failing, fail) = AsyncStream<Void>.makeStream()
    let staged = try staged()
    let card = try controller(
      sessions,
      prepare: { staged },
      install: { _, _, _ throws(UpdateFailure) in
        started.finish()
        for await _ in failing {}
        throw .launch
      }
    )
    await update(card)
    for await _ in installing {}
    let cleanup = card.prepareToQuit()
    fail.finish()
    await cleanup?.value
    #expect(sessions.resumes == 0)
  }

  @Test("a new copy that couldn't be stopped keeps its card and Echo closed until it is gone, then Echo is put back")
  func unstoppedSettles() async throws {
    let sessions = FakeSessions()
    let (gone, goes) = AsyncStream<Void>.makeStream()
    var recovered = 0
    let staged = try staged()
    let card = try controller(
      sessions,
      prepare: { staged },
      install: { _, _, _ throws(UpdateFailure) in throw .unstopped },
      othersGone: { for await _ in gone {} },
      recover: {
        recovered += 1
        return true
      }
    )
    await update(card)
    await eventually { card.phase == .failed(.unstopped, release) }
    card.dismiss()
    card.check()
    #expect(card.phase == .failed(.unstopped, release))
    #expect(sessions.resumes == 0)
    goes.finish()
    await eventually { sessions.resumes == 1 }
    #expect(recovered == 1)
    #expect(card.phase == .failed(.launch, release))
  }

  @Test("a new copy gone while another install holds Echo's folder leaves the install to the next launch, Echo open")
  func unstoppedWhileBusy() async throws {
    let sessions = FakeSessions()
    let staged = try staged()
    let card = try controller(
      sessions,
      prepare: { staged },
      install: { _, _, _ throws(UpdateFailure) in throw .unstopped },
      recover: { () throws(UpdateFailure) in throw .busy }
    )
    await update(card)
    await eventually { card.phase == .failed(.unfinished, release) }
    #expect(sessions.resumes == 1)
  }

  @Test("an update waits for every session to end and the person to be here, then installs and quits")
  func waitsThenInstalls() async throws {
    let sessions = FakeSessions()
    sessions.idle = false
    var installed = 0
    var quits = 0
    let staged = try staged()
    let card = try controller(
      sessions,
      prepare: { staged },
      install: { _, _, _ in installed += 1 },
      quit: { quits += 1 }
    )
    await update(card)
    await eventually { card.phase == .waiting }
    #expect(sessions.closes == 0)
    sessions.idle = true
    await eventually { quits == 1 }
    #expect(sessions.closes == 1)
    #expect(installed == 1)
    #expect(card.handedOff)
  }

  @Test("an update sharing isn't ready for waits as long as sharing says, then asks again")
  func asksAgainWhenSharingSays() async throws {
    let sessions = FakeSessions()
    sessions.answer = .retry(after: .seconds(7))
    let (waits, waited) = AsyncStream<Duration>.makeStream()
    let (steps, step) = AsyncStream<Void>.makeStream()
    let clock = UpdateClock(
      now: { Date(timeIntervalSinceReferenceDate: 1_000_000) },
      pause: { duration in
        waited.yield(duration)
        for await _ in steps { return }
      }
    )
    var installed = 0
    let staged = try staged()
    let card = try controller(sessions, prepare: { staged }, install: { _, _, _ in installed += 1 }, clock: clock)
    await update(card)
    var asked = waits.makeAsyncIterator()
    #expect(await asked.next() == .seconds(7))
    #expect(card.phase == .waiting)
    sessions.answer = .closed
    step.yield()
    await eventually { installed == 1 }
    #expect(sessions.closes == 2)
    step.finish()
  }

  @Test("an update never installs while the person is away, even if they leave while Echo closes")
  func waitsForThePerson() async throws {
    let sessions = FakeSessions()
    sessions.present = false
    sessions.closing = { sessions.present = false }
    var installed = 0
    let staged = try staged()
    let card = try controller(sessions, prepare: { staged }, install: { _, _, _ in installed += 1 })
    await update(card)
    await eventually { card.phase == .waiting }
    #expect(sessions.closes == 0)
    sessions.present = true
    await eventually { sessions.resumes == 1 }
    #expect(installed == 0)
    #expect(card.phase == .waiting)
    sessions.closing = {}
    sessions.present = true
    await eventually { installed == 1 }
  }

  @Test("Retry after another account ran Echo installs the copy it kept, without downloading again")
  func retryKeepsCopy() async throws {
    let sessions = FakeSessions()
    var others = true
    var installs: [URL] = []
    var prepared = 0
    let staged = try staged()
    let card = try controller(
      sessions,
      prepare: {
        prepared += 1
        return staged
      },
      install: { staged, _, _ throws(UpdateFailure) in
        installs.append(staged.folder)
        if others { throw .inUse }
      }
    )
    await update(card)
    await eventually { card.phase == .failed(.inUse, release) }
    #expect(FileManager.default.fileExists(atPath: staged.folder.path))
    others = false
    card.primary()
    await eventually { card.handedOff }
    #expect(prepared == 1)
    #expect(installs == [staged.folder, staged.folder])
  }

  @Test("a check asked for while a quiet one runs shows how that one ends, even when it fails")
  func quietThenAsked() async throws {
    let (answers, answer) = AsyncStream<Void>.makeStream()
    var checks = 0
    let card = try controller(
      FakeSessions(),
      check: { _ throws(UpdateFailure) in
        checks += 1
        for await _ in answers {}
        throw .network
      }
    )
    card.checkWhenOpened()
    #expect(card.phase == .quietCheck)
    card.check()
    #expect(card.phase == .checking)
    answer.finish()
    await eventually { card.phase == .failed(.network, nil) }
    #expect(checks == 1)
  }

  @Test("opening the window doesn't check by itself once the person turned that off")
  func checksOnlyWhenOn() throws {
    let preferences = try preferences()
    preferences.checksForUpdates = false
    let card = try controller(FakeSessions(), preferences: preferences)
    card.checkWhenOpened()
    #expect(card.phase == .idle)
    #expect(preferences.lastUpdateCheck == nil)
  }

  @Test("a check made by opening the window shows nothing unless a newer version is out")
  func quietCheckIsQuiet() async throws {
    let card = try controller(FakeSessions()) { _ throws(UpdateFailure) in throw .network }
    card.checkWhenOpened()
    #expect(card.phase == .quietCheck)
    await eventually { card.phase == .idle }
  }
}
