#if DEBUG
  import SwiftUI

  /// The window's motion, to watch in a preview: open a Mac and see connecting give way to the picture as the sidebar
  /// slides away and the card darkens, bring the sidebar over the picture and put it away, ask to switch, disconnect,
  /// and hide or show the sidebar with no Mac shown, all as the window would.
  struct MainMotionSample: View {
    @State private var state = PreviewStates.mainHome
    @State private var visit = 0

    var body: some View {
      MainView(state: state, send: apply) {
        PreviewStates.wallpaper
      }
      .frame(width: PreviewStates.mainSize.width, height: PreviewStates.mainSize.height)
      .task(id: visit) {
        guard visit > 0 else { return }
        guard (try? await Task.sleep(for: .seconds(1.2))) != nil else { return }
        arrive()
      }
    }

    // What the window does with each event, near enough to watch the motion.
    private func apply(_ event: MainEvent) {
      switch event {
      case .toggleSidebar where state.isOnStage:
        state.sidebar.overlay.toggle()
      case .toggleSidebar:
        state.sidebar.mode = state.sidebar.mode == .hidden ? .shown : .hidden
      case .dismissSidebarOverlay:
        state.sidebar.overlay = false
      case .open:
        state.header = PreviewStates.headerConnecting
        state.stage = .connecting(PreviewStates.connecting)
        visit += 1
      case .select where state.isOnStage:
        state.sidebar.overlay = false
        state.prompt = PreviewStates.switchPrompt
      case .stay:
        state.prompt = nil
      case .viewer(.leave), .confirmSwitch:
        visit = 0
        state = PreviewStates.mainHome
      default:
        break
      }
    }

    private func arrive() {
      var arrived = PreviewStates.mainOnStage
      arrived.hint?.visit = visit
      state = arrived
    }
  }
#endif
