import AppKit
import EchoUI
import SwiftUI

/// The glyph's images: the Echo mark as a template, so it takes the menu bar's own colour, except In use, a white mark
/// on a system-blue capsule like the camera and screen recording indicators.
enum MenuGlyph {
  // The mark's height in the menu bar, and in the In use capsule.
  private static let height: CGFloat = 13
  private static let capsuleHeight: CGFloat = 18
  private static let capsuleMark: CGFloat = 11
  private static let capsulePadding: CGFloat = 6

  // A rep for 1x and 2x screens.
  private static let scales = [1.0, 2.0]

  static let idle = template(active: false)
  static let sharing = template(active: true)
  static let inUse = capsule()

  /// The image for a state; connecting is the idle mark, breathing.
  static func image(_ state: GlyphState) -> NSImage {
    switch state {
    case .idle, .connecting: idle
    case .sharing: sharing
    case .inUse: inUse
    }
  }

  private static func template(active: Bool) -> NSImage {
    let image = render(mark(active: active, height: height, color: .black), size: markSize(height))
    image.isTemplate = true
    return image
  }

  // The capsule is drawn when shown, so its system blue follows a switch between light and dark; the white mark on it
  // is drawn once.
  private static func capsule() -> NSImage {
    let markSize = markSize(capsuleMark)
    let white = render(mark(active: true, height: capsuleMark, color: .white), size: markSize)
    let size = CGSize(width: markSize.width + capsulePadding * 2, height: capsuleHeight)
    return NSImage(size: size, flipped: false) { bounds in
      NSColor.systemBlue.setFill()
      NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        .fill()
      white.draw(
        in: NSRect(origin: NSPoint(x: capsulePadding, y: (bounds.height - markSize.height) / 2), size: markSize)
      )
      return true
    }
  }

  private static func markSize(_ height: CGFloat) -> CGSize {
    let width = height * EchoMark.box.width / EchoMark.box.height
    return CGSize(width: width.rounded(), height: height)
  }

  private static func mark(active: Bool, height: CGFloat, color: Color) -> some View {
    let square = height * EchoMark.square / EchoMark.box.height
    let size = markSize(height)
    return EchoMark(active: active)
      .foregroundStyle(color)
      .frame(width: square, height: square)
      .frame(width: size.width, height: size.height)
      .clipped()
  }

  // A rep for each screen scale. If drawing fails, a system symbol keeps the item visible.
  private static func render(_ view: some View, size: CGSize) -> NSImage {
    let image = NSImage(size: size)
    for scale in scales {
      let renderer = ImageRenderer(content: view)
      renderer.scale = scale
      if let cgImage = renderer.cgImage {
        let rep = NSBitmapImageRep(cgImage: cgImage)
        rep.size = size
        image.addRepresentation(rep)
      }
    }
    guard !image.representations.isEmpty else {
      return NSImage(systemSymbolName: "circle.circle", accessibilityDescription: nil) ?? image
    }
    return image
  }
}
