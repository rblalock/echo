import SwiftUI

/// A body over a footer, as tall as both want up to `most`: then the body, a scroll view, takes what the footer leaves,
/// and the footer stays whole at the bottom. Its height is fixed by what it holds, never by what it is offered, so a
/// window sized to it fits it, and is never taller than `most`.
struct FooterLayout: Layout {
  /// The most it is ever drawn: the screen's room for the window.
  let most: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width
    let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
    let widest =
      heights.map(\.width)
      .max() ?? .zero
    let tallest = heights.map(\.height)
      .reduce(.zero, +)
    return CGSize(width: width ?? widest, height: min(tallest, most))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    guard let body = subviews.first, let footer = subviews.last, subviews.count > 1 else {
      return
    }
    let footerHeight = footer.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
    let bodyHeight = max(bounds.height - footerHeight, .zero)
    body.place(
      at: bounds.origin,
      proposal: ProposedViewSize(width: bounds.width, height: bodyHeight)
    )
    footer.place(
      at: CGPoint(x: bounds.minX, y: bounds.minY + bodyHeight),
      proposal: ProposedViewSize(width: bounds.width, height: footerHeight)
    )
  }
}
