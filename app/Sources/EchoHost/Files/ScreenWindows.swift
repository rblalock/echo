import CoreGraphics
import Foundation

/// The windows on this Mac's screen, as the window server lists them front to back, those that draw anything.
enum ScreenWindows {
  /// The windows on screen now.
  ///
  /// - Returns: Front to back.
  static func listed() -> [FrontWindow] {
    let listed = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    return listed.compactMap { info -> FrontWindow? in
      let alpha = info[kCGWindowAlpha as String] as? Double ?? 1
      guard alpha > 0, let number = (info[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
        let bounds = (info[kCGWindowBounds as String] as? NSDictionary)
          .flatMap({ CGRect(dictionaryRepresentation: $0 as CFDictionary) })
      else {
        return nil
      }
      let owner = (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value ?? 0
      let layer = (info[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
      return FrontWindow(number: number, owner: owner, layer: layer, bounds: bounds)
    }
  }
}
