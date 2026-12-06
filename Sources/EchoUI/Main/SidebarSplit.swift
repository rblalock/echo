import SwiftUI

/// The sidebar beside the card, and the toggle over them in the window's space. It keeps its own drawn copy of the
/// sidebar's mode, so each change moves as one: the sidebar's edge, the card's leading edge and the header's words
/// travel together on ``Motion/slide``, the sidebar's content laid out at its whole width and cut off by its edge, and
/// pressed again mid-way every part turns back from where it is. Under Reduce Motion nothing slides: hiding fades the
/// content out before the card takes its room at once, showing makes room at once and fades it in, and a newer change
/// calls off a pending fade. Shown over the card, the sidebar slides in from the window's edge on the same spring, or
/// fades under Reduce Motion, and a click on the card puts it away; the card is never laid out for it.
struct SidebarSplit<Card: View>: View {
  private let sidebar: SidebarState
  /// How the window is laid out: the card loses its inset while the stage takes the screen, and the toggle rides in
  /// the title bar with the header while a picture does.
  private let layout: WindowLayout
  /// How much of the window's chrome shows (``MainState/chromeShare``): the card's inset and the toggle with it.
  private let chromeShare: CGFloat
  /// Where the window buttons end, which the toggle stands a gap after.
  private let windowButtons: CGPoint
  private let send: (MainEvent) -> Void
  /// The card, given how the sidebar stands as it moves.
  private let card: (SidebarSlide) -> Card
  /// The mode drawn now, which follows the sidebar's on its animation.
  @State private var drawn: SidebarMode
  /// The mode the sidebar last came to rest in.
  @State private var rested: SidebarMode
  /// Whether its content shows, which only Reduce Motion and full screen fade.
  @State private var showsContent: Bool
  /// Whether the sidebar shows over the card, which follows the state's on its animation.
  @State private var showsOverlay: Bool
  /// Each change calls off what an earlier one left to finish.
  @State private var generation = 0
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  init(
    sidebar: SidebarState,
    layout: WindowLayout,
    chromeShare: CGFloat,
    windowButtons: CGPoint,
    send: @escaping (MainEvent) -> Void,
    @ViewBuilder card: @escaping (SidebarSlide) -> Card
  ) {
    self.sidebar = sidebar
    self.layout = layout
    self.chromeShare = chromeShare
    self.windowButtons = windowButtons
    self.send = send
    self.card = card
    _drawn = State(initialValue: sidebar.mode)
    _rested = State(initialValue: sidebar.mode)
    _showsContent = State(initialValue: sidebar.mode != .hidden)
    _showsOverlay = State(initialValue: sidebar.overlay)
  }

  var body: some View {
    HStack(spacing: .zero) {
      Sidebar(state: sidebar.besideCard, send: send)
        .opacity(showsContent ? 1 : 0)
        .frame(width: MainLayout.sidebarRoom(drawn), alignment: .leading)
        .clipped()
        .disabled(sidebar.mode == .hidden || sidebar.overlay || drawn == .hidden)
        .allowsHitTesting(drawn != .hidden)
        .accessibilityHidden(drawn == .hidden)
      card(SidebarSlide(drawn: drawn, settling: reduceMotion ? drawn : sidebar.mode, rested: rested))
        .padding(.leading, layout.stageTakesScreen ? 0 : MainLayout.cardLeading(drawn) * chromeShare)
    }
    .overlay {
      if showsOverlay {
        Color.clear
          .contentShape(Rectangle())
          .onTapGesture { send(.dismissSidebarOverlay) }
          .accessibilityHidden(true)
      }
    }
    .overlay(alignment: .leading) {
      if showsOverlay {
        SidebarOverlay(state: sidebar, send: send)
          .disabled(!sidebar.overlay)
          .transition(overlayTransition)
      }
    }
    .overlay(alignment: .topLeading) {
      // In the title band beside the header, after the window buttons; with a picture taking the screen, it rides in
      // the title bar with the header.
      if !layout.headerRidesInBar {
        let origin = MainLayout.toggleOrigin(buttons: windowButtons)
        SidebarToggle(
          state: sidebar,
          shown: showsOverlay || drawn != .hidden,
          onStage: layout == .message && !showsOverlay,
          send: send
        )
        .padding(.leading, origin.x)
        .padding(.top, origin.y)
        .opacity(chromeShare)
      }
    }
    .onChange(of: sidebar.mode) { _, mode in shift(to: mode) }
    .onChange(of: sidebar.overlay) { _, shows in
      withAnimation(reduceMotion ? nil : Motion.slide) {
        showsOverlay = shows
      }
    }
  }

  // Slides in from the window's edge and back; under Reduce Motion it fades.
  private var overlayTransition: AnyTransition {
    guard !reduceMotion else {
      let fade = OpacityTransition()
        .animation(Motion.reduced)
      return AnyTransition(fade)
    }
    let slide = MoveTransition(edge: .leading)
      .animation(Motion.slide)
    return AnyTransition(slide)
  }

  private func shift(to mode: SidebarMode) {
    generation += 1
    let current = generation
    // In full screen a visit starting or ending moves between two layouts that don't slide into each other: they
    // cross-fade.
    guard !reduceMotion, !layout.isFullScreen else { return shiftAtOnce(to: mode, generation: current) }
    showsContent = true
    withAnimation(Motion.slide) {
      drawn = mode
    } completion: {
      // Only once the sidebar has come to rest, and only if no newer change came meanwhile: the card's lines then
      // take their new room at once.
      guard generation == current else { return }
      var still = Transaction()
      still.disablesAnimations = true
      withTransaction(still) { rested = mode }
    }
  }

  private func shiftAtOnce(to mode: SidebarMode, generation current: Int) {
    let fade = reduceMotion ? Motion.reduced : Motion.strong(Motion.crossFade)
    if mode == .hidden {
      withAnimation(fade) {
        showsContent = false
      } completion: {
        guard generation == current else { return }
        settle(mode)
      }
      return
    }
    settle(mode)
    withAnimation(fade) { showsContent = true }
  }

  private func settle(_ mode: SidebarMode) {
    var still = Transaction()
    still.disablesAnimations = true
    withTransaction(still) {
      drawn = mode
      rested = mode
    }
  }
}

#if DEBUG
  #Preview("Motion") {
    MainMotionSample()
  }
#endif
