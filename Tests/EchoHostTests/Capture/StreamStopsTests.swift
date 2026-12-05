import ScreenCaptureKit
import Testing

@testable import EchoHost

struct StreamStopsTests {
  @Test("a stream the person stopped, or stopped once Screen Recording was taken away, says Screen Recording is off")
  func recordingOff() {
    #expect(StreamStops.reason(SCStreamError(.userDeclined), screenRecording: true) == .screenRecordingOff)
    #expect(StreamStops.reason(SCStreamError(.systemStoppedStream), screenRecording: false) == .screenRecordingOff)
  }

  @Test("a stream stopped for any other reason, such as its display going, is a failure the viewer is told of")
  func failed() {
    #expect(StreamStops.reason(SCStreamError(.systemStoppedStream), screenRecording: true) == .captureFailed)
  }
}
