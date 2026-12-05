import EchoLink
import Foundation

/// What a Mac's page says beyond its row: whether it was ever paired, where it was found, and when it was last opened
/// from this Mac, with the time and calendar to say it in.
struct PageFacts {
  /// The ids of the listed Macs never paired with this one.
  var unpaired: Set<String> = []
  /// Where each listed Mac was found, by its row's id.
  var routes: [String: MacRoute] = [:]
  /// When each Mac was last opened, by its ``ListedMac/choiceID``.
  var lastOpened: [String: Date] = [:]
  /// The time now.
  var now = Date.now
  /// The calendar the words are in.
  var calendar = Calendar.current
}
