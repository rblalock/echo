import Foundation

/// The file as saved before lists had serials: the list and its signature alone. Read once, while no list was saved
/// with a serial, so it can't stand in for a newer one.
struct UnnumberedList: Codable {
  let list: Data
  let seal: Data
}
