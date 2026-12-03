import AppKit
import EchoWire
import Testing

@testable import EchoApp

struct InputMappingTests {
  @Test("a point in the picture becomes a fraction from the top left, kept inside the picture")
  func position() {
    let area = CGRect(x: 0, y: 0, width: 200, height: 100)
    #expect(InputMapping.position(CGPoint(x: 0, y: 100), in: area) == (0, 0))
    #expect(InputMapping.position(CGPoint(x: 200, y: 0), in: area) == (65535, 65535))
    #expect(InputMapping.position(CGPoint(x: 100, y: 50), in: area) == (32768, 32768))
    #expect(InputMapping.position(CGPoint(x: -20, y: 400), in: area) == (0, 0))
  }

  @Test("in full screen the picture sits between bars, and a point maps to the picture, not the screen")
  func letterboxed() {
    let bounds = CGRect(x: 0, y: 0, width: 1600, height: 1000)
    let area = InputMapping.picture(of: CGSize(width: 1920, height: 1080), in: bounds)
    #expect(area.width == 1600)
    #expect(abs(area.height - 900) < 0.01)
    #expect(abs(area.minY - 50) < 0.01)
    #expect(InputMapping.position(CGPoint(x: 0, y: 950), in: area) == (0, 0))
    #expect(InputMapping.move(to: CGPoint(x: 800, y: 20), in: area, pressed: 0) == nil)
  }

  @Test("a move outside the picture isn't sent, unless a button is held: a drag may leave the picture")
  func moveOutside() {
    let bounds = CGRect(x: 0, y: 0, width: 200, height: 100)
    #expect(InputMapping.move(to: CGPoint(x: 300, y: 50), in: bounds, pressed: 0) == nil)
    #expect(InputMapping.move(to: CGPoint(x: 300, y: 50), in: bounds, pressed: 1)?.x == 65535)
    #expect(InputMapping.move(to: CGPoint(x: 100, y: 50), in: bounds, pressed: 0) != nil)
  }

  @Test("the modifiers go as held, and only the Fn key carries Fn: arrows and function keys don't")
  func modifiers() throws {
    #expect(InputMapping.modifiers([.command, .shift, .numericPad]) == [.command, .shift])
    let arrow = try #require(InputMapping.key(code: 123, down: true, flags: [.function, .numericPad, .shift]))
    #expect(arrow.modifiers == .shift)
  }

  @Test("with both Shifts down, letting go of one is an up, though Shift stays held")
  func twoShifts() throws {
    let bothDown = NSEvent.ModifierFlags(rawValue: NSEvent.ModifierFlags.shift.rawValue | 0x02 | 0x04)
    #expect(InputMapping.modifierKey(code: 60, flags: bothDown)?.down == true)
    let rightOnly = NSEvent.ModifierFlags(rawValue: NSEvent.ModifierFlags.shift.rawValue | 0x04)
    let leftUp = try #require(InputMapping.modifierKey(code: 56, flags: rightOnly))
    #expect(!leftUp.down)
    #expect(leftUp.modifiers == .shift)
    #expect(InputMapping.modifierKey(code: 0, flags: [.command]) == nil)
  }

  @Test("as input starts, each modifier key held goes down by its own side, and Caps Lock and Fn never do")
  func held() {
    // Left ⇧ and right ⌘ held, Caps Lock on, Fn held: right Command (54) and left Shift (56) go down, by code, each
    // with ⇧, ⌘ and Caps Lock as held, never Fn.
    let flags = NSEvent.ModifierFlags(
      rawValue: NSEvent.ModifierFlags([.shift, .command, .capsLock, .function]).rawValue | 0x02 | 0x10
    )
    let keys = InputMapping.held(flags)
    #expect(keys.map(\.code) == [54, 56])
    #expect(keys.allSatisfy { $0.down })
    #expect(keys.allSatisfy { $0.modifiers == [.shift, .command, .capsLock] })
    #expect(InputMapping.held([.capsLock, .function]).isEmpty)
    #expect(InputMapping.held([]).isEmpty)
  }

  @Test("a modifier held with neither side's bit goes down as its left key")
  func heldWithoutSide() {
    let option = InputMapping.held([.option])
    #expect(option.map(\.code) == [58])
    let rightShiftAndOption = NSEvent.ModifierFlags(rawValue: NSEvent.ModifierFlags([.shift, .option]).rawValue | 0x04)
    let both = InputMapping.held(rightShiftAndOption)
    #expect(both.map(\.code) == [58, 60])
  }

  @Test("only ⌘V is the paste, with Caps Lock on too; ⌘⇧V and plain V aren't")
  func paste() {
    #expect(InputMapping.isPaste("v", .command))
    #expect(InputMapping.isPaste("V", [.command, .capsLock]))
    #expect(!InputMapping.isPaste("v", [.command, .shift]))
    #expect(!InputMapping.isPaste("v", []))
  }

  @Test("held buttons and button numbers map to the wire's")
  func buttons() {
    #expect(InputMapping.buttons(0b101) == [.left, .other])
    #expect(InputMapping.button(3) == 3)
    #expect(InputMapping.button(99) == 31)
  }

  @Test("a trackpad scroll keeps its fractions of a point; a mouse wheel goes in lines")
  func scroll() {
    let trackpad = InputMapping.scroll(dx: -1.25, dy: 3.5, precise: true, phase: .changed, momentum: [])
    #expect(trackpad == Scroll(dx: -125, dy: 350, lines: false, phase: .changed, momentum: .none))
    let wheel = InputMapping.scroll(dx: 0, dy: -1, precise: false, phase: [], momentum: [])
    #expect(wheel == Scroll(dx: 0, dy: -100, lines: true, phase: .none, momentum: .none))
  }
}
