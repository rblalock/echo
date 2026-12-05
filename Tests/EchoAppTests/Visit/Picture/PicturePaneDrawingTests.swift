import AppKit
import CoreVideo
import EchoHost
import EchoTestSupport
import EchoViewer
import Testing

@testable import EchoApp

@MainActor
struct PicturePaneDrawingTests {
  // A Metal layer shows what is presented to it through the image queue it keeps as its contents, the same one for
  // every picture; contents set by hand, as clearing them, take the queue's place and nothing presented shows after.
  @Test("a visit's end leaves the layer's image queue in place, so the next visit's pictures reach the screen")
  func secondVisitDraws() async throws {
    let defaults = try #require(UserDefaults(suiteName: "echo-tests-pane-drawing"))
    let pane = PicturePane(preferences: Preferences(defaults), leftOut: HiddenWindows())
    pane.frame = NSRect(x: 0, y: 0, width: 320, height: 200)
    pane.layoutSubtreeIfNeeded()
    try draw(on: pane)
    await eventually { pane.metalLayer.contents != nil }
    let queue = try #require(pane.metalLayer.contents as AnyObject?)
    pane.end()
    #expect(pane.metalLayer.contents as AnyObject? === queue)
    try draw(on: pane)
    #expect(pane.metalLayer.contents as AnyObject? === queue)
  }

  // A visit as the viewer runs one, a renderer for the pane's layer and a gate of its own, drawing one picture through
  // them.
  private func draw(on pane: PicturePane) throws {
    let renderer = try #require(PictureRenderer(layer: pane.metalLayer))
    let gate = PictureGate()
    pane.begin(ViewerInput { _ in })
    let sink = gate.sink(renderer)
    let picture = try #require(Self.picture())
    let drawn = sink.draw(picture) { _ in }
    #expect(drawn)
  }

  // A small 4:4:4 picture, as the decoder hands them over.
  private static func picture() -> CVPixelBuffer? {
    let attributes = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary
    var buffer: CVPixelBuffer?
    let status = CVPixelBufferCreate(nil, 64, 40, kCVPixelFormatType_444YpCbCr8BiPlanarVideoRange, attributes, &buffer)
    return status == kCVReturnSuccess ? buffer : nil
  }
}
