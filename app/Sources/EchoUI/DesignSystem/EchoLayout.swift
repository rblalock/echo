import SwiftUI

/// Echo's geometry, drawn in a 100-point square: a disc in front, a ring behind, a clean gap between.
enum EchoLayout {
  static let square: CGFloat = 100
  static let box = CGSize(width: 68, height: 46)
  static let front = CGPoint(x: 39, y: 50)
  static let behind = CGPoint(x: 61, y: 50)
  static let disc: CGFloat = 22
  static let gap: CGFloat = 27
  static let ring: CGFloat = 18.75
  static let ringWidth: CGFloat = 6.5
}
