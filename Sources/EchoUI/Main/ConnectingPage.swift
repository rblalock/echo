import SwiftUI

/// Connecting, on the card: Echo's mark with its rings, the message's title and line, and Cancel in glass under them.
struct ConnectingPage: View {
  let message: ViewerMessage
  let send: (ViewerEvent) -> Void

  var body: some View {
    VStack(spacing: MainLayout.connectingGap) {
      EchoRings()
      VStack(spacing: ViewerLayout.bodyGap) {
        Text(message.title)
          .font(Typography.stateTitle)
          .accessibilityAddTraits(.isHeader)
        Text(message.body)
          .font(Typography.body)
          .foregroundStyle(.secondary)
      }
      .contentTransition(.opacity)
      if let cancel = message.secondary {
        Button(cancel.title) { send(cancel.event) }
          .buttonStyle(.capsule(.plain, .large))
      }
    }
    .multilineTextAlignment(.center)
    .animation(Motion.strong(Motion.crossFade), value: message)
    .pageFrame()
  }
}

#if DEBUG
  #Preview("Connecting and still connecting") {
    VStack(spacing: 0) {
      ConnectingPage(message: PreviewStates.connecting) { _ in }
        .frame(width: 640, height: 360)
        .background(Palette.card)
      Divider()
      ConnectingPage(message: PreviewStates.stillConnecting) { _ in }
        .frame(width: 640, height: 360)
        .background(Palette.card)
    }
  }

  #Preview("Connecting, dark") {
    ConnectingPage(message: PreviewStates.connecting) { _ in }
      .frame(width: 640, height: 360)
      .background(Palette.card)
      .preferredColorScheme(.dark)
  }
#endif
