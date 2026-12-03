import Foundation

/// The prompt's words.
enum ApprovalWords {
  static let message = String(
    localized: "Allow it only if you are expecting it.",
    comment: "Approval prompt: a Mac is asking to use this one"
  )
  static let control = String(localized: "Let it control this Mac", comment: "Approval prompt: checkbox")
  static let remember = String(localized: "Remember this Mac", comment: "Approval prompt: checkbox")
  static let deny = String(localized: "Don't Allow", comment: "Approval prompt: button")
  static let allow = String(localized: "Allow", comment: "Approval prompt: button")

  static func title(_ name: String) -> String {
    String(localized: "\(name) wants to use this Mac", comment: "Approval prompt: title")
  }

  static func codeLabel(_ name: String) -> String {
    String(localized: "Check that \(name) shows", comment: "Approval prompt: above the code")
  }

  static func countdown(_ time: String) -> String {
    String(localized: "Closes in \(time) if you don't answer.", comment: "Approval prompt: time left, as 0:52")
  }
}
