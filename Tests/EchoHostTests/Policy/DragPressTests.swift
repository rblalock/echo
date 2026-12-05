import Testing

@testable import EchoHost

struct DragPressTests {
  @Test("a press is held from the button going down until it goes up, or everything is let go")
  func heldUntilUp() {
    var press = DragPress()
    #expect(press.pressed(stops: 0) == nil)
    press.down(count: 7, stops: 0)
    #expect(press.pressed(stops: 0) == 7)
    press.up()
    #expect(press.pressed(stops: 0) == nil)
  }

  @Test("a press made before input last stopped being taken is no longer the viewer's")
  func forgottenOnceInputStops() {
    var press = DragPress()
    press.down(count: 7, stops: 0)
    #expect(press.pressed(stops: 1) == nil)
  }

  @Test("a press is good for one offer")
  func oneOffer() {
    var press = DragPress()
    press.down(count: 7, stops: 0)
    press.offered()
    #expect(press.pressed(stops: 0) == nil)
  }
}
