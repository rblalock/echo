import SwiftUI

/// A sidebar beside a card, and the toggle over them in the window's space, as the main window and Settings both stand.
/// It keeps its own drawn copy of the sidebar's mode, so each change moves as one: the sidebar's edge, the card's
/// leading edge and the header's words travel together on ``Motion/slide``, the sidebar's content laid out at its whole
/// width and cut off by its edge, and pressed again mid-way every part turns back from where it is. Under Reduce Motion
/// nothing slides: hiding fades the content out before the card takes its room at once, showing makes room at once and
/// fades it in, and a newer change calls off a pending fade. Shown over the card, the sidebar slides in from the
/// window's edge on the same spring, or fades under Reduce Motion, and a click on the card puts it away; the card is
/// never laid out for it.
struct SidebarSplit<Side: View, Card: View>: View {
  /// Beside the card or hidden.
  private let mode: SidebarMode
  /// Whether it shows over the card instead (``SidebarState/overlay``).
  private let overlay: Bool
  /// How the window is laid out: the card loses its inset while the stage takes the screen, and the toggle rides in
  /// the title bar with the header while a picture does.
  private let layout: WindowLayout
  /// How much of the window's chrome shows (``MainState/chromeShare``): the card's inset and the toggle with it.
  private let chromeShare: CGFloat
  /// Where the window buttons end, which the toggle stands a gap after.
  private let windowButtons: CGPoint
  private let toggleWords: SidebarToggleState
  private let toggle: () -> Void
  private let dismissOverlay: () -> Void
  /// The sidebar's content, given whether it shows over the card.
  private let sidebar: (_ overCard: Bool) -> Side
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

  /// Creates the split.
  ///
  /// - Parameters:
  ///   - mode: Beside the card or hidden.
  ///   - overlay: Whether the sidebar shows over the card instead.
  ///   - layout: How the window is laid out.
  ///   - chromeShare: How much of the window's chrome shows.
  ///   - windowButtons: Where the window buttons end.
  ///   - toggleWords: The toggle's words.
  ///   - toggle: Hides or shows the sidebar, as the toggle is pressed.
  ///   - dismissOverlay: Puts away the sidebar shown over the card, as the card is clicked.
  ///   - sidebar: The sidebar's content, given whether it shows over the card.
  ///   - card: The card, given how the sidebar stands as it moves.
  init(
    mode: SidebarMode,
    overlay: Bool = false,
    layout: WindowLayout = .window,
    chromeShare: CGFloat = 1,
    windowButtons: CGPoint,
    toggleWords: SidebarToggleState,
    toggle: @escaping () -> Void,
    dismissOverlay: @escaping () -> Void = {},
    @ViewBuilder sidebar: @escaping (_ overCard: Bool) -> Side,
    @ViewBuilder card: @escaping (SidebarSlide) -> Card
  ) {
    self.mode = mode
    self.overlay = overlay
    self.layout = layout
    self.chromeShare = chromeShare
    self.windowButtons = windowButtons
    self.toggleWords = toggleWords
    self.toggle = toggle
    self.dismissOverlay = dismissOverlay
    self.sidebar = sidebar
    self.card = card
    _drawn = State(initialValue: mode)
    _rested = State(initialValue: mode)
    _showsContent = State(initialValue: mode != .hidden)
    _showsOverlay = State(initialValue: overlay)
  }

  var body: some View {
    HStack(spacing: .zero) {
      sidebar(false)
        .opacity(showsContent ? 1 : 0)
        .frame(width: MainLayout.sidebarRoom(drawn), alignment: .leading)
        .clipped()
        .disabled(mode == .hidden || overlay || drawn == .hidden)
        .allowsHitTesting(drawn != .hidden)
        .accessibilityHidden(drawn == .hidden)
      card(SidebarSlide(drawn: drawn, settling: reduceMotion ? drawn : mode, rested: rested))
        .padding(.leading, layout.stageTakesScreen ? 0 : MainLayout.cardLeading(drawn) * chromeShare)
    }
    .overlay {
      if showsOverlay {
        Color.clear
          .contentShape(Rectangle())
          .onTapGesture(perform: dismissOverlay)
          .accessibilityHidden(true)
      }
    }
    .overlay(alignment: .leading) {
      if showsOverlay {
        SidebarOverlay {
          sidebar(true)
        }
        .disabled(!overlay)
        .transition(overlayTransition)
      }
    }
    .overlay(alignment: .topLeading) {
      // In the title band beside the header, after the window buttons; with a picture taking the screen, it rides in
      // the title bar with the header.
      if !layout.headerRidesInBar {
        let origin = MainLayout.toggleOrigin(buttons: windowButtons)
        SidebarToggle(
          words: toggleWords,
          shown: showsOverlay || drawn != .hidden,
          onStage: layout == .message && !showsOverlay,
          toggle: toggle
        )
        .padding(.leading, origin.x)
        .padding(.top, origin.y)
        .opacity(chromeShare)
      }
    }
    .onChange(of: mode) { _, mode in shift(to: mode) }
    .onChange(of: overlay) { _, shows in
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
