import EchoUI
import Foundation

/// The permission guide's state: which permission and where it sits among those this place needs, what to do as a
/// checklist with the step to do now lit, and where it stands.
enum GuidePresenter {
  /// The guide.
  ///
  /// - Parameters:
  ///   - progress: How far the person is with the permission guided.
  ///   - needed: The permissions this place needs, which the label counts.
  ///   - states: Where each permission stands.
  ///   - macOS: This Mac's macOS, which names the permissions.
  ///   - translocated: Whether Echo runs from where macOS moves a downloaded app, so it must be moved first.
  ///   - reopening: Whether Echo is opening again.
  /// - Returns: What the card draws.
  static func state(
    progress: GuideProgress,
    needed: Set<Permission>,
    states: [Permission: Bool],
    macOS: OperatingSystemVersion,
    translocated: Bool,
    reopening: Bool
  ) -> GuideState {
    let permission = progress.permission
    let name = permission.title(on: macOS)
    let order = Permission.guideOrder.filter(needed.contains)
    let label =
      if order.count > 1, let index = order.firstIndex(of: permission) {
        GuideWords.label(index + 1, order.count, name)
      } else {
        name
      }
    let last = GuideProgress.next(after: permission, needed: needed, states: states) == nil
    let status: GuideState.Status =
      if reopening {
        .reopening(SettingsWords.reopening)
      } else if progress.done {
        .on(last ? GuideWords.allSet : GuideWords.isOn(name))
      } else {
        .waiting(GuideWords.waiting)
      }
    guard !translocated else {
      return GuideState(
        label: label,
        title: nil,
        wellCaption: nil,
        steps: [],
        hint: nil,
        status: status,
        close: GuideWords.close,
        moveFirst: GuideMove(text: GuideWords.moveFirst, action: SettingsWords.showInFinder),
        showsGhost: false
      )
    }
    let top = permission == .screenRecording
    let waiting = !progress.done && !reopening
    return GuideState(
      label: label,
      title: progress.stale ? GuideWords.staleTitle : top ? GuideWords.dragTitleTop : GuideWords.dragTitle,
      line: progress.stale ? GuideWords.staleLine : nil,
      wellCaption: GuideWords.wellCaption,
      steps: steps(progress),
      hint: progress.stale ? nil : GuideWords.alreadyOn,
      status: status,
      reopen: top && (progress.dropped || progress.stale) && waiting ? SettingsWords.reopen : nil,
      close: GuideWords.close,
      showsGhost: waiting && !progress.dropped
    )
  }

  // The checklist: drag, the switch, and for Screen Recording Quit & Reopen; for an old entry, remove it and drag
  // Echo in again. The drag step is lit until a drag lands; then Screen Recording lights the rest together, as Echo
  // can't see its switch and macOS's sheet comes as it turns on, and Accessibility lights the next one.
  private static func steps(_ progress: GuideProgress) -> [GuideStep] {
    let reopens = progress.permission == .screenRecording
    let first: [(id: String, text: String, detail: String?)] =
      if progress.stale {
        [("remove", GuideWords.stepRemove, nil), ("addAgain", GuideWords.stepAddAgain, GuideWords.orPlus)]
      } else if reopens {
        [
          ("drag", GuideWords.stepDragTop, GuideWords.orPlus),
          ("switch", GuideWords.stepSwitch, GuideWords.password),
        ]
      } else {
        [
          ("drag", GuideWords.stepDrag, GuideWords.orPlus),
          ("switch", GuideWords.stepSwitchAccessibility, GuideWords.password),
        ]
      }
    let all = reopens ? first + [("quitReopen", GuideWords.stepQuitReopen, GuideWords.quitReopenDetail)] : first
    return all.enumerated()
      .map { index, step in
        let state = stepState(index, progress)
        let spoken = [step.text, step.detail].compactMap { $0 }
          .joined(separator: " ")
        return GuideStep(
          id: step.id,
          number: index + 1,
          text: step.text,
          detail: step.detail,
          state: state,
          accessibilityLabel: GuideWords.step(index + 1, word(state), spoken)
        )
      }
  }

  private static func stepState(_ index: Int, _ progress: GuideProgress) -> GuideStep.State {
    if progress.done {
      return .done
    }
    guard progress.dropped else {
      return index == 0 ? .current : .later
    }
    if index == 0 {
      return .done
    }
    return progress.permission == .screenRecording || index == 1 ? .current : .later
  }

  private static func word(_ state: GuideStep.State) -> String {
    switch state {
    case .done: GuideWords.stepDone
    case .current: GuideWords.stepNow
    case .later: GuideWords.stepLater
    }
  }
}
