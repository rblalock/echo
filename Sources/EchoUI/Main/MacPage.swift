import SwiftUI

/// A Mac's page on the card: the Mac drawn large, thin and grey with its state on its corner, its name with the
/// pencil that changes it and its icon, how it is reached, the button that opens it, and a note under it. An offline
/// Mac's page is faded.
struct MacPage: View {
  let page: MacPageState
  let send: (MainEvent) -> Void

  var body: some View {
    VStack(spacing: MainLayout.pageGap) {
      DeviceBadge(device: page.symbol, badge: page.badge, figure: .page, ground: Palette.card)
      Text(page.name)
        .font(Typography.pageTitle)
        .accessibilityAddTraits(.isHeader)
        // Beside the name without moving it off the page's middle.
        .overlay(alignment: .trailing) {
          Button {
            send(.edit(.mac(page.id), .onPage))
          } label: {
            Image(systemName: "pencil")
          }
          .buttonStyle(.circle(.quiet, .small))
          .help(page.edit)
          .accessibilityLabel(page.edit)
          .macEditor(page.editor, for: .mac(page.id), at: .onPage, arrowEdge: .trailing) { send(.editor($0)) }
          .offset(x: ControlLayout.smallButton + MainLayout.pencilGap)
        }
        .padding(.top, MainLayout.pageTitleGap)
      if let line = page.line {
        Text(line)
          .font(Typography.body)
          .foregroundStyle(.secondary)
      }
      Button(page.open) {
        send(.open(id: page.id))
      }
      .buttonStyle(.capsule(.primary, .page))
      .disabled(!page.canOpen)
      .padding(.top, MainLayout.openGap)
      if let note = page.note {
        Text(note)
          .font(Typography.small)
          .foregroundStyle(.tertiary)
      }
    }
    .multilineTextAlignment(.center)
    .opacity(page.isDimmed ? MainLayout.dimmed : 1)
    .pageFrame()
  }
}

#if DEBUG
  #Preview("Every Mac") {
    ScrollView {
      VStack(spacing: 0) {
        ForEach(PreviewStates.macPages, id: \.name) { page in
          MacPage(page: page) { _ in }
            .frame(width: 640, height: 400)
            .background(Palette.card)
          Divider()
        }
      }
    }
    .frame(height: 800)
  }

  #Preview("Every Mac, dark") {
    ScrollView {
      VStack(spacing: 0) {
        ForEach(PreviewStates.macPages, id: \.name) { page in
          MacPage(page: page) { _ in }
            .frame(width: 640, height: 400)
            .background(Palette.card)
          Divider()
        }
      }
    }
    .frame(height: 800)
    .preferredColorScheme(.dark)
  }
#endif
