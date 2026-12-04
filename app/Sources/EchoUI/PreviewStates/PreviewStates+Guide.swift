#if DEBUG
  extension PreviewStates {
    private static func step(
      _ id: String,
      _ number: Int,
      _ text: String,
      _ detail: String?,
      _ state: GuideStep.State
    ) -> GuideStep {
      let word =
        switch state {
        case .done: "done"
        case .current: "now"
        case .later: "later"
        }
      let spoken = [text, detail].compactMap { $0 }
        .joined(separator: " ")
      return GuideStep(
        id: id,
        number: number,
        text: text,
        detail: detail,
        state: state,
        accessibilityLabel: "Step \(number), \(word), \(spoken)"
      )
    }

    private static let orPlus = "Or click + and choose Echo in Applications."
    private static let password = "macOS may ask for your password."
    private static let quitReopenDetail = "Echo opens again and picks up here."
    private static let alreadyOn = "Already on there? Remove Echo with −, then drag it in again."
    private static let wellCaption = "Drag this icon into System Settings."

    /// Accessibility, as the guide opens on it from Setup with both permissions needed.
    static let guideAccessibility = GuideState(
      label: "1 of 2 · Accessibility",
      title: "Drag Echo into the list",
      wellCaption: wellCaption,
      steps: [
        step("drag", 1, "Drag Echo into the list.", orPlus, .current),
        step("switch", 2, "Make sure Echo's switch is on.", password, .later),
      ],
      hint: alreadyOn,
      status: .waiting("Waiting for you…"),
      close: "Close",
      showsGhost: true
    )

    /// Accessibility once System Settings took the drop.
    static let guideAccessibilityDropped: GuideState = {
      var state = guideAccessibility
      state.steps = [
        step("drag", 1, "Drag Echo into the list.", orPlus, .done),
        step("switch", 2, "Make sure Echo's switch is on.", password, .current),
      ]
      state.showsGhost = false
      return state
    }()

    /// Screen Recording once the drop landed: the switch and Quit & Reopen lit together, with Reopen for Later.
    static let guideScreenRecording = GuideState(
      label: "2 of 2 · Screen & System Audio Recording",
      title: "Drag Echo into the top list",
      wellCaption: wellCaption,
      steps: [
        step("drag", 1, "Drag Echo into the top list.", orPlus, .done),
        step("switch", 2, "Turn on Echo's switch.", password, .current),
        step("quitReopen", 3, "Click Quit & Reopen.", quitReopenDetail, .current),
      ],
      hint: alreadyOn,
      status: .waiting("Waiting for you…"),
      reopen: "Reopen",
      close: "Close",
      showsGhost: false
    )

    /// Accessibility turned on: every step ticked.
    static let guideOn: GuideState = {
      var state = guideAccessibility
      state.steps = [
        step("drag", 1, "Drag Echo into the list.", orPlus, .done),
        step("switch", 2, "Make sure Echo's switch is on.", password, .done),
      ]
      state.status = .on("Accessibility is on.")
      state.showsGhost = false
      return state
    }()

    /// Screen Recording on after reopening, with nothing left.
    static let guideAllSet: GuideState = {
      var state = guideScreenRecording
      state.steps = [
        step("drag", 1, "Drag Echo into the top list.", orPlus, .done),
        step("switch", 2, "Turn on Echo's switch.", password, .done),
        step("quitReopen", 3, "Click Quit & Reopen.", quitReopenDetail, .done),
      ]
      state.status = .on("All set.")
      state.reopen = nil
      return state
    }()

    /// Accessibility still off after macOS's notice: an old entry.
    static let guideStale = GuideState(
      label: "1 of 2 · Accessibility",
      title: "Echo is listed, but still off",
      line: "An older copy of Echo left this entry behind.",
      wellCaption: wellCaption,
      steps: [
        step("remove", 1, "Select Echo in the list and click −.", nil, .current),
        step("addAgain", 2, "Drag Echo in again.", orPlus, .later),
      ],
      hint: nil,
      status: .waiting("Waiting for you…"),
      close: "Close",
      showsGhost: true
    )

    /// Screen Recording still off after reopening, the drop having landed.
    static let guideStaleScreenRecording: GuideState = {
      var state = guideStale
      state.label = "Screen & System Audio Recording"
      state.steps = [
        step("remove", 1, "Select Echo in the list and click −.", nil, .current),
        step("addAgain", 2, "Drag Echo in again.", orPlus, .later),
        step("quitReopen", 3, "Click Quit & Reopen.", quitReopenDetail, .later),
      ]
      state.reopen = "Reopen"
      return state
    }()

    /// Echo run from outside Applications.
    static let guideMoveFirst = GuideState(
      label: "1 of 2 · Accessibility",
      title: nil,
      wellCaption: nil,
      steps: [],
      hint: nil,
      status: .waiting("Waiting for you…"),
      close: "Close",
      moveFirst: GuideMove(text: "Move Echo to Applications first, then open it from there.", action: "Show in Finder"),
      showsGhost: false
    )

    /// Echo reopening from the card.
    static let guideReopening: GuideState = {
      var state = guideScreenRecording
      state.status = .reopening("Reopening…")
      state.reopen = nil
      return state
    }()

    /// Every guide state, by name.
    static let everyGuide: [(name: String, state: GuideState)] = [
      ("Accessibility", guideAccessibility),
      ("Accessibility, dropped", guideAccessibilityDropped),
      ("Screen Recording, dropped", guideScreenRecording),
      ("On", guideOn),
      ("All set", guideAllSet),
      ("An old entry", guideStale),
      ("An old entry, Screen Recording", guideStaleScreenRecording),
      ("Move first", guideMoveFirst),
      ("Reopening", guideReopening),
    ]
  }
#endif
