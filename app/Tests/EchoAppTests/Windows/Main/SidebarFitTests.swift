import EchoUI
import Testing

@testable import EchoApp

@MainActor
struct SidebarFitTests {
  @Test("the toggle shows the sidebar over the card while the window is too narrow")
  func narrow() {
    let narrow = SidebarFit(hidden: false)
      .refitted(width: 600, onStage: false)
    #expect(narrow.mode(onStage: false) == .hidden)
    let toggled = narrow.toggled(onStage: false)
    #expect(toggled.overlayShown(onStage: false))
    let putAway = toggled.toggled(onStage: false)
    #expect(!putAway.overlayShown(onStage: false))
    let widened = toggled.refitted(width: 800, onStage: false)
    #expect(widened.mode(onStage: false) == .shown)
    #expect(!widened.overlayShown(onStage: false))
  }

  @Test("the toggle shows the sidebar over the card while a Mac is shown, which leaves it where the person put it")
  func onStage() {
    let fit = SidebarFit(hidden: false)
    #expect(fit.mode(onStage: true) == .hidden)
    let over = fit.toggled(onStage: true)
    #expect(over.overlayShown(onStage: true))
    #expect(!over.hidden)
    #expect(!over.overlayShown(onStage: false))
    #expect(over.mode(onStage: false) == .shown)
  }

  @Test("the person's choice is kept while the sidebar shows over the card")
  func choiceKept() {
    let hidden = SidebarFit(hidden: false)
      .toggled(onStage: false)
    #expect(hidden.hidden)
    #expect(hidden.mode(onStage: false) == .hidden)
    let over = hidden.refitted(width: 600, onStage: false)
      .toggled(onStage: false)
    #expect(over.overlayShown(onStage: false))
    #expect(over.hidden)
    #expect(over.dismissed().hidden)
  }
}
