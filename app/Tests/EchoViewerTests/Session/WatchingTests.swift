import EchoViewer
import EchoWire
import Testing

struct WatchingTests {
  @Test("a lock and its unlocking never hide that the Mac lets this one only watch")
  func lockKeepsWatchOnly() {
    var watching = Watching(name: "isswork")
    watching.note(.watchOnly)
    watching.note(.locked)
    watching.note(.unlocked)
    #expect(watching.control == .watchOnly)
    #expect(!watching.locked)
  }

  @Test("control comes back after Accessibility is turned on there")
  func controlBack() {
    var watching = Watching(name: "isswork")
    watching.note(.accessibilityOff)
    #expect(watching.control == .needsAccessibility)
    watching.note(.controlBack)
    #expect(watching.control == .allowed)
  }

  private let builtIn = DisplayInfo(
    id: 1,
    name: "Built-in",
    pixelWidth: 3024,
    pixelHeight: 1964,
    pointWidth: 1512,
    pointHeight: 982
  )
  private let studio = DisplayInfo(
    id: 2,
    name: "Studio",
    pixelWidth: 5120,
    pixelHeight: 2880,
    pointWidth: 2560,
    pointHeight: 1440
  )

  @Test("a picture problem lasts until a picture starts")
  func pictureProblem() {
    var watching = Watching(name: "isswork")
    watching.note(.pictureFailed)
    #expect(watching.pictureProblem == .pictureFailed)
    watching.pictureStarted(StreamStarted(generation: 1, display: 1, width: 10, height: 10))
    #expect(watching.pictureProblem == nil)
  }

  @Test("the first display shows until another is chosen, and a started stream names the display shown")
  func displays() throws {
    var watching = Watching(name: "isswork")
    watching.describe(Displays(firstOf: [builtIn, studio]))
    #expect(watching.display == builtIn)
    watching.pictureStarted(StreamStarted(generation: 2, display: 2, width: 10, height: 10))
    #expect(watching.display == studio)
    watching.describe(Displays(firstOf: [builtIn, studio]))
    #expect(watching.display == studio)
    watching.describe(Displays(firstOf: [builtIn]))
    #expect(watching.display == builtIn)
  }

  @Test("an ended session and a blocked clipboard are kept")
  func events() {
    var watching = Watching(name: "isswork")
    watching.note(.clipboardNotAllowed)
    watching.note(.ended)
    #expect(watching.clipboardNotAllowed)
    #expect(watching.ended)
  }

  @Test("trying again sets every picture problem aside until the picture starts or fails again")
  func retry() {
    var watching = Watching(name: "isswork")
    watching.note(.pictureFailed)
    watching.retry()
    #expect(watching.pictureProblem == nil)
    #expect(watching.retrying)
    watching.note(.pictureFailed)
    #expect(!watching.retrying)
    watching.couldntDecode()
    watching.retry()
    #expect(!watching.cantDecode)
    watching.pictureStarted(StreamStarted(generation: 2, display: 1, width: 800, height: 500))
    #expect(!watching.retrying)
  }

  @Test("the shown display takes its new size when its mode changes there")
  func newMode() {
    var watching = Watching(name: "isswork")
    watching.describe(Displays(firstOf: [builtIn, studio]))
    var bigger = builtIn
    bigger.pixelWidth = builtIn.pixelWidth * 2
    watching.describe(Displays(firstOf: [bigger, studio]))
    #expect(watching.display == bigger)
  }
}
