import SwiftUI

/// The card beside the sidebar, under the title band its header stands in as a toolbar's would: inset from the window's
/// trailing and bottom edges, its corner nested in the window's, with a hairline edge. Its ground darkens while a
/// visit's picture has it. In full screen with the stage taking the screen (``WindowLayout``) it loses its inset, edge
/// and corner: a picture stands alone, its header in the title bar; a message keeps its header over its dark ground.
/// The picture is always laid out at its own room, which never has the sidebar in it, hanging from the stage's
/// trailing edge and cut off at its leading edge as the sidebar moves; it shows only while the stage has it, and never
/// changes size, so its first report already has the size it keeps.
struct Card<Picture: View>: View {
  let state: MainState
  let slide: SidebarSlide
  let send: (MainEvent) -> Void
  let picture: Picture
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    VStack(spacing: .zero) {
      if !state.layout.headerRidesInBar {
        // On the window's ground, never the card's, so it keeps its ink as the card darkens; over a message that takes
        // the screen, on the message's dark ground.
        CardHeader(header: state.header, leading: headerLeading, hold: headerHold, onStage: takesScreen, send: send)
          // Its last control as far from the window's edge with no card's inset beside it.
          .padding(.trailing, takesScreen ? WindowChrome.cardInset : .zero)
          // On the way out of full screen its band opens and its words come in with the window's move.
          .frame(height: WindowChrome.titleBand * state.chromeShare, alignment: .bottom)
          .clipped()
          .opacity(state.chromeShare)
      }
      card
    }
    // Under a title bar that stays in full screen, the stage starts below it.
    .padding(.top, takesScreen ? state.band : .zero)
    .background {
      if takesScreen {
        Palette.cardOnStage
      }
    }
    .padding([.trailing, .bottom], chrome(WindowChrome.cardInset))
  }

  private var card: some View {
    ZStack {
      pictureLayer
      stage
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .overlay {
      if state.prompt != nil {
        Palette.scrim
          .transition(scrimFade)
      }
    }
    .clipShape(shape)
    .overlay(alignment: .top) {
      if let prompt = state.prompt {
        SwitchPrompt(prompt: prompt, send: send)
          .padding(.top, MainLayout.promptTop)
          .transition(PageEntrance.arriving(reduceMotion: reduceMotion, leaving: Motion.strong(Motion.cardOut)))
      }
    }
    .background {
      shape
        .fill(state.isOnStage ? Palette.cardOnStage : Palette.card)
        .animation(reduceMotion ? Motion.reduced : Motion.cardGround, value: state.isOnStage)
    }
    .overlay {
      shape
        .strokeBorder(
          state.isOnStage ? Palette.cardStrokeOnStage : Palette.cardStroke,
          lineWidth: ControlLayout.hairline
        )
        .opacity(takesScreen ? 0 : state.chromeShare)
        .allowsHitTesting(false)
    }
  }

  // The picture, framed at its room; it fades in as the sidebar slides away, never zooming, and goes as a message
  // cross-fades in.
  private var pictureLayer: some View {
    Color.clear
      .overlay(alignment: .trailing) {
        picture
          .frame(width: state.pictureRoom.width, height: state.pictureRoom.height)
      }
      .clipped()
      .padding(chrome(MainLayout.stageInset))
      .opacity(showsPicture ? 1 : 0)
      .animation(pictureFade, value: showsPicture)
      // Kept while the visit keeps the card, so a message in the picture's place and back never plays it again.
      .overlay(alignment: .bottom) {
        if let hint = state.hint {
          ControlHint(hint: hint)
            .id([hint.visit, hint.plays])
            .padding(.bottom, MainLayout.stageInset + MainLayout.hintBottom)
            .opacity(showsPicture ? 1 : 0)
        }
      }
      .accessibilityHidden(!showsPicture)
  }

  @ViewBuilder private var stage: some View {
    switch state.stage {
    case .mac(let page):
      MacPage(page: page, send: send)
        .transition(PageEntrance.arriving(reduceMotion: reduceMotion))
    case .empty(let page):
      EmptyPage(page: page, send: send)
        .transition(PageEntrance.arriving(reduceMotion: reduceMotion))
    case .connecting(let message):
      ConnectingPage(message: message) { send(.viewer($0)) }
        .transition(PageEntrance.arriving(reduceMotion: reduceMotion))
    case .message(let message):
      ViewerMessageView(message: message, ground: messageGround) { send(.viewer($0)) }
        .darkOnStage(state.isOnStage)
        .transition(PageEntrance.arriving(reduceMotion: reduceMotion))
    case .picture:
      EmptyView()
    }
  }

  // Rounded in a window; square while the stage takes the screen.
  private var shape: RoundedRectangle {
    RoundedRectangle(cornerRadius: chrome(WindowChrome.cardRadius), style: .continuous)
  }

  // A measure of the window's chrome: none while the stage takes the screen, and as much of it as shows on the way out
  // of full screen (``MainState/chromeShare``).
  private func chrome(_ measure: CGFloat) -> CGFloat {
    takesScreen ? .zero : measure * state.chromeShare
  }

  private var takesScreen: Bool {
    state.layout.stageTakesScreen
  }

  private var showsPicture: Bool {
    state.stage == .picture
  }

  private var headerLeading: CGFloat {
    MainLayout.headerLeading(mode: slide.drawn, buttons: state.windowButtons, stageTakesScreen: takesScreen)
  }

  private var headerHold: CGFloat {
    slide.wordsHold {
      MainLayout.headerLeading(mode: $0, buttons: state.windowButtons, stageTakesScreen: takesScreen)
    }
  }

  // A message stands on the card's ground, the dark one while the visit keeps the stage.
  private var messageGround: Color {
    state.isOnStage ? Palette.cardOnStage : Palette.card
  }

  // The scrim fades in with a change of state and out as quickly as the prompt's card.
  private var scrimFade: some Transition {
    AsymmetricTransition(
      insertion: OpacityTransition()
        .animation(Motion.strong(Motion.crossFade)),
      removal: OpacityTransition()
        .animation(Motion.strong(Motion.cardOut))
    )
  }

  // In on the picture's own fade, starting with the slide; out on a cross-fade as a message comes in.
  private var pictureFade: Animation {
    guard showsPicture else {
      return Motion.strong(Motion.crossFade)
    }
    return reduceMotion ? Motion.reduced : Motion.pictureIn
  }
}

#if DEBUG
  #Preview("A Mac's page, and a visit on the stage") {
    HStack(spacing: 0) {
      ForEach([PreviewStates.mainHome, PreviewStates.mainOnStage], id: \.isOnStage) { state in
        Card(state: state, slide: SidebarSlide(.hidden), send: { _ in }, picture: PreviewStates.wallpaper)
          .frame(width: PreviewStates.cardWidth, height: PreviewStates.mainSize.height)
          .background(Palette.groundRecessed)
      }
    }
  }
#endif
