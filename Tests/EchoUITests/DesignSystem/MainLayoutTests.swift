import CoreGraphics
import Testing

@testable import EchoUI

struct MainLayoutTests {
  @Test("the window buttons, the toggle and the header's controls share one line, with even room round the controls")
  func centreLine() {
    let line = WindowChrome.titleBand / 2
    #expect(line == MainLayout.windowButtons.y)
    let toggle = MainLayout.toggleOrigin(buttons: MainLayout.windowButtons)
    #expect(toggle.y + MainLayout.toggleSide / 2 == line)
    let above = line - ViewerLayout.control / 2
    let below = WindowChrome.titleBand - (line + ViewerLayout.control / 2)
    #expect(above == below)
    #expect(above == MainLayout.headerRoom)
    #expect(WindowChrome.cardInset + MainLayout.headerTrailing == MainLayout.headerRoom)
  }

  @Test("the picture stands the stage's inset inside the card on every side, and the card under the title band")
  func pictureFramed() {
    let window = CGSize(width: 1120, height: 728)
    let room = MainLayout.pictureRoom(window: window, isFullScreen: false, band: .zero, chromeShare: 1)
    let sides = (window.width - room.width - WindowChrome.cardInset * 2) / 2
    let top = window.height - room.height - WindowChrome.cardInset - sides
    #expect(sides == MainLayout.stageInset)
    #expect(top == WindowChrome.titleBand + MainLayout.stageInset)
  }

  @Test("the picture's room in full screen is the whole window, with or without a picture")
  func fullScreenRoom() {
    let window = CGSize(width: 1512, height: 982)
    #expect(MainLayout.pictureRoom(window: window, isFullScreen: true, band: .zero, chromeShare: 1) == window)
  }

  @Test("on the way out of full screen the picture's room keeps only the chrome that shows")
  func chromeShare() {
    let window = CGSize(width: 1120, height: 728)
    let none = MainLayout.pictureRoom(window: window, isFullScreen: false, band: .zero, chromeShare: 0)
    let all = MainLayout.pictureRoom(window: window, isFullScreen: false, band: .zero, chromeShare: 1)
    #expect(none == window)
    let chrome = MainLayout.pictureChrome
    #expect(all == CGSize(width: window.width - chrome.width, height: window.height - chrome.height))
  }

  @Test("the toggle stands after the window buttons, level with them, wherever macOS draws them")
  func toggle() {
    let buttons = CGPoint(x: 78.5, y: 27)
    let toggle = MainLayout.toggleOrigin(buttons: buttons)
    #expect(toggle.x > buttons.x)
    #expect(toggle.y + MainLayout.toggleSide / 2 == buttons.y)
  }

  @Test("the header's words clear the toggle while the sidebar is hidden, and keep their own inset beside it")
  func headerLeading() {
    let buttons = CGPoint(x: 78.5, y: 27)
    let toggle = MainLayout.toggleOrigin(buttons: buttons)
    let words =
      WindowChrome.cardInset + MainLayout.headerLeading(mode: .hidden, buttons: buttons, stageTakesScreen: false)
    #expect(words > toggle.x + MainLayout.toggleSide)
    let overMessage = MainLayout.headerLeading(mode: .hidden, buttons: buttons, stageTakesScreen: true)
    #expect(overMessage > toggle.x + MainLayout.toggleSide)
    #expect(MainLayout.headerLeading(mode: .shown, buttons: buttons, stageTakesScreen: false) == MainLayout.headerInset)
  }

  @Test("the first window takes its first size, or as much of a small screen as it can")
  func openingSize() {
    #expect(MainLayout.openingSize(screen: nil) == MainLayout.firstSize)
    #expect(MainLayout.openingSize(screen: CGSize(width: 1728, height: 1079)) == MainLayout.firstSize)
    #expect(MainLayout.openingSize(screen: CGSize(width: 1000, height: 700)) == CGSize(width: 900, height: 630))
  }

  @Test("a window held near the sidebar's width never flips between its two layouts")
  func threshold() {
    let fit = MainLayout.wholeSidebar
    #expect(fit.isAbove(700, wasAbove: false))
    #expect(!fit.isAbove(699, wasAbove: false))
    #expect(fit.isAbove(690, wasAbove: true))
    #expect(!fit.isAbove(687, wasAbove: true))
  }
}
