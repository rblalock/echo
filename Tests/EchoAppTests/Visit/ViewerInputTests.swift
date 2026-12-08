import AppKit
import EchoTestSupport
import EchoViewer
import EchoWire
import Testing

@testable import EchoApp
@testable import EchoLink

@MainActor
struct ViewerInputTests {
  private static let onClipboard = FileEnd.landed(FileLanding(outcome: .onClipboard, name: "a.pdf"))
  private let pasteboard = NSPasteboard(name: NSPasteboard.Name("dev.theiskaa.echo.tests.\(UUID())"))

  @Test("a paste sends what was copied here before its ⌘V, and input that came meanwhile after it, in order")
  func paste() async throws {
    let recorder = Recorder<InputMessage>()
    let input = ViewerInput(clipboard: Clipboard(pasteboard) { .ask }) { recorder.record($0) }
    pasteboard.clearContents()
    pasteboard.setString("copied here", forType: .string)
    let paste = try #require(Key(code: 9, down: true, modifiers: .command))
    let up = try #require(Key(code: 9, down: false, modifiers: .command))
    input.paste(paste)
    input.input(.key(up))
    let text = try #require(ClipboardText("copied here"))
    await eventually { recorder.all.count == 3 }
    #expect(recorder.all == [.clipboard(text), .key(paste), .key(up)])
    pasteboard.releaseGlobally()
  }

  @Test("arriving in the window sends a new copy only where macOS doesn't ask")
  func arrive() throws {
    let recorder = Recorder<InputMessage>()
    let asking = ViewerInput(clipboard: Clipboard(pasteboard) { .ask }) { recorder.record($0) }
    let allowed = ViewerInput(clipboard: Clipboard(pasteboard) { .alwaysAllow }) { recorder.record($0) }
    pasteboard.clearContents()
    pasteboard.setString("copied here", forType: .string)
    asking.arrive()
    #expect(recorder.all.isEmpty)
    allowed.arrive()
    #expect(recorder.all == [.clipboard(try #require(ClipboardText("copied here")))])
    pasteboard.releaseGlobally()
  }

  @Test("a paste of files holds its ⌘V and the input behind it until they are on the other Mac's clipboard")
  func pasteFiles() async throws {
    let recorder = Recorder<InputMessage>()
    let pasted = Recorder<ClipboardCopy>()
    let (steps, step) = AsyncStream<PasteHold.Step>.makeStream()
    let input = ViewerInput(
      clipboard: Clipboard(pasteboard) { .alwaysAllow },
      pasting: { copy in
        pasted.record(copy)
        for await next in steps {
          return next
        }
        return .missed
      },
      send: { recorder.record($0) }
    )
    pasteboard.clearContents()
    pasteboard.writeObjects([URL(filePath: "/tmp/a.pdf") as NSURL])
    let paste = try #require(Key(code: 9, down: true, modifiers: .command))
    let up = try #require(Key(code: 9, down: false, modifiers: .command))
    input.paste(paste)
    input.input(.key(up))
    await eventually { pasted.all.count == 1 }
    #expect(pasted.all == [.files([URL(filePath: "/tmp/a.pdf")])])
    #expect(recorder.all.isEmpty)
    step.yield(.paste)
    await eventually { recorder.all.count == 2 }
    #expect(recorder.all == [.key(paste), .key(up)])
    pasteboard.releaseGlobally()
  }

  // An input whose pastes of files or a picture all end as `step`, counting them.
  private func input(
    ending step: PasteHold.Step,
    _ recorder: Recorder<InputMessage>,
    _ pasted: Recorder<ClipboardCopy>,
    holding held: NSEvent.ModifierFlags = .command
  ) -> ViewerInput {
    ViewerInput(
      clipboard: Clipboard(pasteboard) { .alwaysAllow },
      pasting: { copy in
        pasted.record(copy)
        return step
      },
      held: { held },
      send: { recorder.record($0) }
    )
  }

  @Test("a late paste lets its V go with the modifiers held now, so a ⌘ let go meanwhile is let go there too")
  func lateUpLetsGo() async throws {
    let up = try await lateUp(holding: [])
    #expect(up == .key(try #require(Key(code: 9, down: false, modifiers: []))))
  }

  @Test("a late paste never lets its V go with Fn held, which would stick on the other Mac")
  func lateUpWithoutFn() async throws {
    let up = try await lateUp(holding: [.command, .function])
    #expect(up == .key(try #require(Key(code: 9, down: false, modifiers: .command))))
  }

  // The last message a ⌘V sends as its late paste lands, with `held` held by then.
  private func lateUp(holding held: NSEvent.ModifierFlags) async throws -> InputMessage? {
    let recorder = Recorder<InputMessage>()
    let input = input(ending: .late, recorder, Recorder<ClipboardCopy>(), holding: held)
    pasteboard.clearContents()
    pasteboard.writeObjects([URL(filePath: "/tmp/a.pdf") as NSURL])
    let paste = try #require(Key(code: 9, down: true, modifiers: .command))
    let up = try #require(Key(code: 9, down: false, modifiers: .command))
    input.paste(paste)
    input.input(.key(up))
    await eventually { recorder.all.count == 1 }
    input.paste(paste)
    input.input(.key(up))
    await eventually { recorder.all.count == 2 }
    #expect(input.latePasteEnded(Self.onClipboard))
    pasteboard.releaseGlobally()
    return recorder.all.last
  }

  @Test("a ⌘V pressed while a late paste goes waits for it, the input after it going on, and goes once as it lands")
  func pressedWhileLate() async throws {
    let recorder = Recorder<InputMessage>()
    let pasted = Recorder<ClipboardCopy>()
    let input = input(ending: .late, recorder, pasted)
    pasteboard.clearContents()
    pasteboard.writeObjects([URL(filePath: "/tmp/a.pdf") as NSURL])
    let paste = try #require(Key(code: 9, down: true, modifiers: .command))
    let up = try #require(Key(code: 9, down: false, modifiers: .command))
    input.paste(paste)
    input.input(.key(up))
    await eventually { recorder.all.count == 1 }
    input.paste(paste)
    input.input(.key(up))
    input.paste(paste)
    input.input(.key(up))
    await eventually { recorder.all.count == 3 }
    #expect(recorder.all == [.key(up), .key(up), .key(up)])
    #expect(input.latePasteEnded(Self.onClipboard))
    #expect(!input.latePasteEnded(Self.onClipboard))
    #expect(recorder.all == [.key(up), .key(up), .key(up), .key(paste), .key(up)])
    #expect(pasted.all.count == 1)
    pasteboard.releaseGlobally()
  }

  @Test("a let go drops the ⌘V waiting for a late paste, so nothing is pasted when it lands")
  func letGoWhileLate() async throws {
    let recorder = Recorder<InputMessage>()
    let input = input(ending: .late, recorder, Recorder<ClipboardCopy>())
    pasteboard.clearContents()
    pasteboard.writeObjects([URL(filePath: "/tmp/a.pdf") as NSURL])
    let paste = try #require(Key(code: 9, down: true, modifiers: .command))
    let up = try #require(Key(code: 9, down: false, modifiers: .command))
    input.paste(paste)
    input.input(.key(up))
    await eventually { recorder.all.count == 1 }
    input.paste(paste)
    input.input(.key(up))
    await eventually { recorder.all.count == 2 }
    input.input(.letGo(LetGo()))
    #expect(!input.latePasteEnded(Self.onClipboard))
    #expect(recorder.all == [.key(up), .key(up), .letGo(LetGo())])
    pasteboard.releaseGlobally()
  }

  @Test("a newer copy pasted while a late paste goes drops the ⌘V waiting for it, which would paste the copy before")
  func newerCopyWhileLate() async throws {
    let recorder = Recorder<InputMessage>()
    let input = input(ending: .late, recorder, Recorder<ClipboardCopy>())
    pasteboard.clearContents()
    pasteboard.writeObjects([URL(filePath: "/tmp/a.pdf") as NSURL])
    let paste = try #require(Key(code: 9, down: true, modifiers: .command))
    let up = try #require(Key(code: 9, down: false, modifiers: .command))
    input.paste(paste)
    input.input(.key(up))
    await eventually { recorder.all.count == 1 }
    input.paste(paste)
    input.input(.key(up))
    await eventually { recorder.all.count == 2 }
    pasteboard.clearContents()
    pasteboard.setString("after", forType: .string)
    input.paste(paste)
    await eventually { recorder.all.count == 4 }
    #expect(!input.latePasteEnded(Self.onClipboard))
    #expect(recorder.all == [.key(up), .key(up), .clipboard(try #require(ClipboardText("after"))), .key(paste)])
    pasteboard.releaseGlobally()
  }

  @Test("files that never landed hold back their ⌘V, and go again with the next ⌘V once told to")
  func pasteMissed() async throws {
    let recorder = Recorder<InputMessage>()
    let pasted = Recorder<ClipboardCopy>()
    let input = input(ending: .missed, recorder, pasted)
    pasteboard.clearContents()
    pasteboard.writeObjects([URL(filePath: "/tmp/a.pdf") as NSURL])
    let paste = try #require(Key(code: 9, down: true, modifiers: .command))
    let up = try #require(Key(code: 9, down: false, modifiers: .command))
    input.paste(paste)
    input.input(.key(up))
    await eventually { recorder.all.count == 1 }
    input.again()
    input.paste(paste)
    await eventually { pasted.all.count == 2 }
    #expect(recorder.all == [.key(up)])
    pasteboard.releaseGlobally()
  }

  @Test("a let go while a paste waits goes at once, and neither the ⌘V nor what came behind it follows")
  func letGoCutsPaste() async throws {
    let recorder = Recorder<InputMessage>()
    let pasted = Recorder<ClipboardCopy>()
    let (steps, step) = AsyncStream<PasteHold.Step>.makeStream()
    let input = ViewerInput(
      clipboard: Clipboard(pasteboard) { .alwaysAllow },
      pasting: { copy in
        pasted.record(copy)
        for await next in steps {
          return next
        }
        return .missed
      },
      send: { recorder.record($0) }
    )
    pasteboard.clearContents()
    pasteboard.writeObjects([URL(filePath: "/tmp/a.pdf") as NSURL])
    let paste = try #require(Key(code: 9, down: true, modifiers: .command))
    let up = try #require(Key(code: 9, down: false, modifiers: .command))
    input.paste(paste)
    input.input(.key(up))
    await eventually { pasted.all.count == 1 }
    input.input(.letGo(LetGo()))
    #expect(recorder.all == [.letGo(LetGo())])
    step.yield(.paste)
    let text = try #require(ClipboardText("after"))
    pasteboard.clearContents()
    pasteboard.setString("after", forType: .string)
    input.paste(paste)
    await eventually { recorder.all.count == 3 }
    #expect(recorder.all == [.letGo(LetGo()), .clipboard(text), .key(paste)])
    pasteboard.releaseGlobally()
  }

  @Test("a let go before a paste is read cuts it short: the clipboard isn't read")
  func letGoBeforeRead() async throws {
    let recorder = Recorder<InputMessage>()
    let pasted = Recorder<ClipboardCopy>()
    let input = input(ending: .paste, recorder, pasted)
    pasteboard.clearContents()
    pasteboard.writeObjects([URL(filePath: "/tmp/a.pdf") as NSURL])
    let paste = try #require(Key(code: 9, down: true, modifiers: .command))
    input.paste(paste)
    input.input(.letGo(LetGo()))
    input.paste(paste)
    await eventually { recorder.all.count == 2 }
    #expect(recorder.all == [.letGo(LetGo()), .key(paste)])
    #expect(pasted.all.count == 1)
    pasteboard.releaseGlobally()
  }

  @Test("another ⌘V pressed while a paste waits that runs late goes only as it lands, never pasting what was there")
  func pressedAgainWhileWaiting() async throws {
    let recorder = Recorder<InputMessage>()
    let pasted = Recorder<ClipboardCopy>()
    let input = input(ending: .late, recorder, pasted)
    pasteboard.clearContents()
    pasteboard.writeObjects([URL(filePath: "/tmp/a.pdf") as NSURL])
    let paste = try #require(Key(code: 9, down: true, modifiers: .command))
    let up = try #require(Key(code: 9, down: false, modifiers: .command))
    input.paste(paste)
    input.paste(paste)
    input.input(.key(up))
    await eventually { recorder.all.count == 1 }
    #expect(recorder.all == [.key(up)])
    #expect(input.latePasteEnded(Self.onClipboard))
    #expect(recorder.all == [.key(up), .key(paste), .key(up)])
    pasteboard.releaseGlobally()
  }
}
