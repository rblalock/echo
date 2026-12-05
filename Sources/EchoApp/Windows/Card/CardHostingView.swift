import SwiftUI

/// A card's content, which acts on the first click as menus do, rather than spending it on taking the keyboard.
final class CardHostingView<Content: View>: FittingHostingView<Content> {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
    true
  }
}
