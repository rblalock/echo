import SwiftUI

extension View {
  /// A page on the card: no wider than a page reads, lifted a little above the middle, centred in the card.
  ///
  /// - Returns: The page, framed.
  func pageFrame() -> some View {
    frame(maxWidth: MainLayout.pageWidth)
      .padding(.bottom, MainLayout.pageLift)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
