import AppKit
import CoreGraphics
import EchoWire
import ScreenCaptureKit

/// What can be shared now: this Mac's displays, main first, and Echo's windows that are left out of the picture.
struct Screen {
  let displays: [SCDisplay]
  let hidden: [SCWindow]
  /// Each display's name, as System Settings shows it, by ID.
  let names: [UInt32: String]

  /// Reads them.
  ///
  /// - Parameter hiding: The window numbers of Echo's own windows to leave out.
  /// - Returns: The displays and the windows left out.
  /// - Throws: ``HostError/screenRecordingOff`` when Echo may not record the screen, ``HostError/captureFailed``
  ///   when ScreenCaptureKit fails for another reason.
  static func current(hiding: Set<UInt32> = []) async throws(HostError) -> Screen {
    let content: SCShareableContent
    do {
      // Every window when some are to be left out, not only those on screen: a window showing another Mac minimised,
      // or full screen on another Space, is left out before it shows. With none to leave out, the lighter list does.
      content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: hiding.isEmpty)
    } catch {
      throw CGPreflightScreenCaptureAccess() ? .captureFailed : .screenRecordingOff
    }
    let main = CGMainDisplayID()
    let pid = ProcessInfo.processInfo.processIdentifier
    let names = await MainActor.run { Self.names() }
    return Screen(
      displays: content.displays.filter { $0.displayID == main } + content.displays.filter { $0.displayID != main },
      hidden: content.windows.filter { $0.owningApplication?.processID == pid && hiding.contains($0.windowID) },
      names: names
    )
  }

  @MainActor
  private static func names() -> [UInt32: String] {
    let number = NSDeviceDescriptionKey("NSScreenNumber")
    let pairs = NSScreen.screens.compactMap { screen in
      let id = screen.deviceDescription[number] as? NSNumber
      return id.map { ($0.uint32Value, screen.localizedName) }
    }
    return Dictionary(pairs) { first, _ in first }
  }

  /// The displays as the viewer is told about them.
  var described: Displays {
    Displays(firstOf: displays.map { describe($0) })
  }

  /// The display with this ID, or the main one.
  ///
  /// - Parameter id: A display's ID from the viewer.
  /// - Returns: The display.
  func display(_ id: UInt32) -> SCDisplay? {
    displays.first { $0.displayID == id } ?? displays.first
  }

  /// A display's size in pixels.
  ///
  /// - Parameter display: The display.
  /// - Returns: Its width and height.
  static func pixels(of display: SCDisplay) -> (width: Int, height: Int) {
    guard let mode = CGDisplayCopyDisplayMode(display.displayID) else {
      return (display.width, display.height)
    }
    return (mode.pixelWidth, mode.pixelHeight)
  }

  private func describe(_ display: SCDisplay) -> DisplayInfo {
    let pixels = Self.pixels(of: display)
    return DisplayInfo(
      id: display.displayID,
      name: names[display.displayID] ?? "",
      pixelWidth: UInt32(pixels.width),
      pixelHeight: UInt32(pixels.height),
      pointWidth: UInt32(display.width),
      pointHeight: UInt32(display.height)
    )
  }
}
