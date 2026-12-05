import EchoWire

/// A connected Mac, as the viewer shows it: each fact the Mac reports kept on its own, so a later notice never hides
/// an earlier one that still holds.
public struct Watching: Equatable, Sendable {
  /// Its name.
  public var name: String
  /// The typical round trip lately, once measured.
  public var roundTrip: Duration?
  /// The display shown, once the Mac has told which it has.
  public var display: DisplayInfo?
  /// Every display the Mac has.
  public var displays: [DisplayInfo] = []
  /// The picture the Mac sends now: its display and size in pixels.
  public var stream: StreamStarted?
  /// Whether its screen is locked.
  public var locked = false
  /// Whether it lets this viewer control it.
  public var control = ControlLeave.allowed
  /// Why it can't show its picture, until a picture starts: Screen Recording off, or a failure.
  public var pictureProblem: Notice?
  /// Whether this Mac couldn't decode the picture it sends, until a key frame decodes.
  public var cantDecode = false
  /// Whether a frame of this session has been drawn, so the window shows the picture only once there is one.
  public var pictureShown = false
  /// Whether the picture was asked for again, until it starts or fails again.
  public var retrying = false
  /// Whether something was copied there that macOS there wouldn't let Echo read.
  public var clipboardNotAllowed = false
  /// Whether files were copied there that Echo there couldn't read, or more than a transfer carries.
  public var filesUnreadable = false
  /// Whether the person there ended the session.
  public var ended = false
  /// Whether the shared Mac has stopped answering for a moment, as when it sleeps or drops off the network: the
  /// picture is paused until it answers, or the link ends.
  public var silent = false
  /// The picture's recent rates and times, once frames flow.
  public var stats: StatsSummary?

  /// Creates the state of a Mac just connected.
  ///
  /// - Parameter name: Its name.
  public init(name: String) {
    self.name = name
  }

  /// Takes in a notice from the Mac.
  ///
  /// - Parameter notice: The notice.
  public mutating func note(_ notice: Notice) {
    switch notice {
    case .locked:
      locked = true
    case .unlocked:
      locked = false
    case .screenRecordingOff, .pictureFailed:
      pictureProblem = notice
      retrying = false
    case .accessibilityOff:
      control = .needsAccessibility
    case .watchOnly:
      control = .watchOnly
    case .controlBack:
      control = .allowed
    case .clipboardNotAllowed:
      clipboardNotAllowed = true
    case .filesUnreadable:
      filesUnreadable = true
    case .ended:
      ended = true
    }
  }

  /// The Mac told which displays it has; the first is shown until another is chosen, and the shown one takes its new
  /// size when its mode changes.
  ///
  /// - Parameter displays: Its displays.
  public mutating func describe(_ displays: Displays) {
    self.displays = displays.list
    // The shown display as it is now, so a new mode there reshapes the window; the first when it's gone.
    display = displays.list.first { $0.id == display?.id } ?? displays.list.first
  }

  /// A picture started, of the display it names, so any earlier problem with it is over.
  ///
  /// - Parameter started: The stream that started.
  public mutating func pictureStarted(_ started: StreamStarted) {
    pictureProblem = nil
    retrying = false
    stream = started
    display = displays.first { $0.id == started.display } ?? display
  }

  /// This Mac gave up decoding the picture.
  public mutating func couldntDecode() {
    cantDecode = true
    retrying = false
  }

  /// A key frame decoded again, so the picture shows.
  public mutating func pictureDecoded() {
    cantDecode = false
  }

  /// The person asked for the picture again: any problem is set aside while it is asked for.
  public mutating func retry() {
    pictureProblem = nil
    cantDecode = false
    retrying = true
  }
}
