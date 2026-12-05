import SwiftUI

/// Echo's buttons: capsules, plain on a control face or filled with the accent.
struct CapsuleButtonStyle: ButtonStyle {
  enum Kind {
    case plain
    case primary
  }

  enum Size {
    case small
    case large

    var height: CGFloat {
      self == .small ? ControlLayout.smallButton : ControlLayout.largeButton
    }

    var padding: CGFloat {
      self == .small ? Spacing.m : ControlLayout.largeButtonPadding
    }

    var font: Font {
      self == .small ? Typography.callout : Typography.name
    }
  }

  var kind = Kind.plain
  var size = Size.small
  var fills = false

  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.colorScheme) private var colorScheme

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(size.font)
      .lineLimit(1)
      .foregroundStyle(kind == .primary ? Palette.onAccent : Color.primary)
      .padding(.horizontal, size.padding)
      .frame(maxWidth: fills ? .infinity : nil, minHeight: size.height, maxHeight: size.height)
      .background {
        Capsule()
          .fill(kind == .primary ? Color.accentColor : Palette.segment)
          // A pressed primary darkens its fill only, as a native prominent button does; its label stays white.
          .brightness(configuration.isPressed && kind == .primary ? ControlLayout.pressedDarken : 0)
          .overlay {
            if kind == .plain {
              Capsule()
                .strokeBorder(Palette.controlStroke, lineWidth: ControlLayout.hairline)
            }
            if configuration.isPressed, kind != .primary {
              Capsule()
                .fill(Palette.fillPressed)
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
    CapsuleButtonStyle(kind: kind, size: size, fills: fills)
  }
}
