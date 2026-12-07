import SwiftUI

/// Echo's buttons: capsules, plain on a control face or filled with the accent, or quiet in a pane of glass; a circle
/// for a symbol alone.
struct CapsuleButtonStyle: ButtonStyle {
  enum Kind {
    /// The control face with a hairline: an action beside another, on the window.
    case plain
    /// Filled with the accent: the one thing to do, on the window.
    case primary
    /// A faint wash of the text's colour, for a button on glass, such as the transfer card's or the switch prompt's:
    /// it sits in the glass, where a control face or the accent would sit on it.
    case quiet
    /// A faint wash of the accent with the accent's words in semibold: the one thing to do on glass, such as Bring,
    /// or the answer Return gives.
    case quietDefault
  }

  enum Size {
    /// In a row, a banner or a card.
    case small
    /// In a message, a prompt or a page.
    case large
    /// A page's one main action, such as opening the Mac it shows, always in its own weight.
    case page

    var height: CGFloat {
      switch self {
      case .small: ControlLayout.smallButton
      case .large: ControlLayout.largeButton
      case .page: ControlLayout.pageButton
      }
    }

    var padding: CGFloat {
      switch self {
      case .small: Spacing.m
      case .large: ControlLayout.largeButtonPadding
      case .page: ControlLayout.pageButtonPadding
      }
    }

    var minWidth: CGFloat? {
      self == .page ? ControlLayout.pageButtonMinWidth : nil
    }

    func font(strong: Bool) -> Font {
      switch self {
      case .small: strong ? Typography.calloutTitle : Typography.callout
      case .large: strong ? Typography.headline : Typography.name
      case .page: Typography.pageButton
      }
    }
  }

  /// The shape around the label.
  enum Outline {
    /// A capsule around words, as wide as they need or, filling, as wide as it is offered.
    case pill(fills: Bool)
    /// A circle the capsule's height across, for a symbol alone, such as a card's ✕.
    case circle
  }

  var kind = Kind.plain
  var size = Size.small
  var outline = Outline.pill(fills: false)

  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.colorScheme) private var colorScheme

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(size.font(strong: kind == .quietDefault))
      .lineLimit(1)
      .foregroundStyle(ink)
      .padding(.horizontal, padding)
      .frame(minWidth: minWidth, maxWidth: maxWidth, minHeight: size.height, maxHeight: size.height)
      .background {
        Capsule()
          .fill(fill(pressed: configuration.isPressed))
          // A pressed primary darkens its fill only, as a native prominent button does; its label stays white.
          .brightness(configuration.isPressed && kind == .primary ? ControlLayout.pressedDarken : 0)
          .overlay {
            if kind == .plain {
              Capsule()
                .strokeBorder(Palette.controlStroke, lineWidth: ControlLayout.hairline)
              if configuration.isPressed {
                Capsule()
                  .fill(Palette.fillPressed)
              }
            }
          }
          .shadow(
            color: Palette.shadow.opacity(kind == .plain && colorScheme == .light ? ControlLayout.buttonShadow : 0),
            radius: ControlLayout.buttonShadowRadius,
            y: ControlLayout.shadowDrop
          )
      }
      .opacity(isEnabled ? 1 : ControlLayout.disabled)
      // A button that becomes usable, or stops being, says so in one soft step; a press answers at once.
      .animation(Motion.strong(Motion.crossFade), value: isEnabled)
      .contentShape(Capsule())
      // The keyboard's focus ring follows the capsule, not the frame around it.
      .contentShape(.focusEffect, Capsule())
  }

  // Under the label: the control face or the accent, or on glass a faint wash that deepens a step while held.
  private func fill(pressed: Bool) -> Color {
    switch kind {
    case .plain: Palette.segment
    case .primary: Color.accentColor
    case .quiet: pressed ? Palette.fillPressed : Palette.fill
    case .quietDefault: pressed ? Palette.accentHeld : Palette.accentSoft
    }
  }

  private var ink: Color {
    switch kind {
    case .plain, .quiet: Color.primary
    case .primary: Palette.onAccent
    case .quietDefault: Palette.acting
    }
  }

  private var padding: CGFloat {
    switch outline {
    case .pill: size.padding
    case .circle: .zero
    }
  }

  private var minWidth: CGFloat? {
    switch outline {
    case .pill: size.minWidth
    case .circle: size.height
    }
  }

  private var maxWidth: CGFloat? {
    switch outline {
    case .pill(let fills): fills ? .infinity : nil
    case .circle: size.height
    }
  }
}

extension ButtonStyle where Self == CapsuleButtonStyle {
  /// A small plain capsule.
  static var capsule: CapsuleButtonStyle {
    CapsuleButtonStyle()
  }

  /// A capsule of a given kind and size.
  static func capsule(_ kind: CapsuleButtonStyle.Kind, _ size: CapsuleButtonStyle.Size, fills: Bool = false)
    -> CapsuleButtonStyle
  {
    CapsuleButtonStyle(kind: kind, size: size, outline: .pill(fills: fills))
  }

  /// A circle of a given kind and size, for a symbol alone.
  static func circle(_ kind: CapsuleButtonStyle.Kind, _ size: CapsuleButtonStyle.Size) -> CapsuleButtonStyle {
    CapsuleButtonStyle(kind: kind, size: size, outline: .circle)
  }
}

#if DEBUG
  #Preview("On the window, and in glass over a picture") {
    VStack(spacing: Spacing.l) {
      HStack(spacing: Spacing.s) {
        Button(PreviewStates.stayWord) {}
          .buttonStyle(.capsule(.plain, .large))
        Button(PreviewStates.bringWord) {}
          .buttonStyle(.capsule(.primary, .large))
        Button(PreviewStates.openWord) {}
          .buttonStyle(.capsule(.primary, .page))
      }
      .padding(Spacing.l)
      .background(Palette.card)
      HStack(spacing: Spacing.s) {
        Button(PreviewStates.bringWord) {}
          .buttonStyle(.capsule(.quietDefault, .small))
        Button {
        } label: {
          Image(systemName: "xmark")
        }
        .buttonStyle(.circle(.quiet, .small))
        Button(PreviewStates.stayWord) {}
          .buttonStyle(.capsule(.quiet, .large))
        Button(PreviewStates.bringWord) {}
          .buttonStyle(.capsule(.quietDefault, .large))
      }
      .padding(CornerCardLayout.padding)
      .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.cornerCard, style: .continuous))
      .padding(Spacing.l)
      .background(PreviewStates.wallpaper)
    }
  }
#endif
