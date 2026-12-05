import SwiftUI

/// The card's page while no other Mac is found, or for "Add a Mac…": Echo's mark in grey, what to do on the other
/// Mac, and Open Setup and Look Again.
struct EmptyPage: View {
  let page: EmptyPageState
  let send: (MainEvent) -> Void

  var body: some View {
    VStack(spacing: MainLayout.pageGap) {
      EchoMark(active: false)
        .foregroundStyle(Palette.device)
        .frame(width: MainLayout.pageMark, height: MainLayout.pageMark)
        .accessibilityHidden(true)
      Text(page.title)
        .font(Typography.stateTitle)
        .accessibilityAddTraits(.isHeader)
      Text(page.detail)
        .font(Typography.body)
        .lineSpacing(Typography.bodyLeading)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
      HStack(spacing: ViewerLayout.actionGap) {
        Button(page.openSetup) { send(.panel(.openSetup)) }
        if let lookAgain = page.lookAgain {
          Button(lookAgain) { send(.lookAgain) }
        }
      }
      .buttonStyle(.glass)
      .controlSize(.large)
      .padding(.top, MainLayout.openGap)
    }
    .multilineTextAlignment(.center)
    .pageFrame()
  }
}

#if DEBUG
  #Preview("No Macs, Add a Mac, and no key") {
    VStack(spacing: 0) {
      ForEach(PreviewStates.emptyPages, id: \.title) { page in
        EmptyPage(page: page) { _ in }
          .frame(width: 640, height: 360)
          .background(Palette.card)
        Divider()
      }
    }
  }

  #Preview("No Macs, dark") {
    EmptyPage(page: PreviewStates.noMacsPage) { _ in }
      .frame(width: 640, height: 360)
      .background(Palette.card)
      .preferredColorScheme(.dark)
  }
#endif
