# Working on Echo

Echo shows and controls one of your Macs from another. One native app, both roles. The maintainers keep the design
notes, the wire's description, the plan and the scripts named below in `internal/`, which is not part of the
repository; with it, read `internal/docs/architecture.md` first and `internal/docs/wire.md` before touching a message.

Four things decide every change, in this order when they conflict:

1. **Fast.** Latency first, then frame rate. A change on the frame or input path comes with numbers.
2. **Sharp.** Full Retina pixels, 4:4:4 colour, and a still screen always ends sharp.
3. **Light.** No dependency outside this repository. No timer, socket or polling while nothing is
   shared or connected. No video bytes while the screen is still.
4. **Clean.** The smallest design that does it well. Add a file, type, setting or message only when the
   work needs it, and say in the change what you left out.

## Everywhere

- No comments unless the code can't say it: a reason, a measured number with its unit, a workaround.
  Never restate the code, never section dividers.
- Plain words in everything a person reads: what happened and what to do next. Never "host", "peer",
  "stream", "QUIC", "TCC" or "daemon" in user-facing text. The two Macs are "this Mac" and its name.
- No package from outside the repository. `Package.swift` files hold no `.package(url:)`. Asking for one
  is a decision for the person, with the Apple API it replaces and why that API can't do it.
- Every constant that tunes speed or quality has its measurement in a comment and a test named after
  the rule it serves. It is never changed to hide a regression.

## Structure

- One Swift package, `app/Package.swift`, one target per responsibility, each library target on one line.
  Levels: `EchoWire` and `EchoUI` are level 0. `EchoLink` is level 1, on Wire.
  `EchoHost` and `EchoViewer` are level 2, on Wire and Link. `EchoApp` is level 3. A target
  depends only on lower levels; Host and Viewer never on each other; only the app and the icon tool use
  `EchoUI`, which imports SwiftUI alone. A target is created in the change that first puts real code
  in it; none exists empty.
- Each front end is its own level-3 executable target over the same levels below it: `EchoApp`, the app with its
  window and its menu bar item, today; a terminal viewer joins beside it as `EchoTerminal`. Everything a front end
  shares lives below level 3: the wire, the link, trust and identity in `EchoLink`, and in `EchoViewer` the session,
  decoding and pacing. What a front end owns stays in it: AppKit input (`InputMapping`, `KeyCapture`) and the
  picture's pane in the app, terminal input and drawing in the terminal. A front end draws through `EchoViewer`'s
  `PictureSink` and sends `EchoWire`'s input messages, so nothing below level 3 knows which one it serves.
- `EchoWire` is pure: no IO, no framework but Foundation. A change to a message's bytes raises the
  version, writes its fixtures into `app/Tests/EchoWireTests/Fixtures/` (by `internal/fixtures/wire/make-v3.py` or
  its successor, from `internal/docs/wire.md` alone), and updates `internal/docs/wire.md`, in the same change. What
  `internal/docs/wire.md` lists under "Never changing" never changes.
- A value that can't go on the wire can't be made: messages check their fields when they are built.
- One type per file, named after it. `Type+Role.swift` for extensions. Tests mirror the source folders.
- Folders inside a package are named for what they hold (`Capture`, `Encode`, `Policy`, `Input`), and
  `Policy` folders are pure.
- The app target is grouped per window (`Windows/`) and per feature that serves one (`Visit/`, the open Mac on the
  main window's card): one controller, one presenter and one words file each.

## Swift

- Swift 6 language mode, macOS 26. The app target defaults to `MainActor` and marks what leaves it
  `nonisolated`. Every package defaults to nonisolated and writes its isolation out.
- Values by default. An `actor` when state is shared. A `class` only where AppKit or a C callback
  demands one.
- Dependencies arrive through `init`. No singletons, no `static let shared`, no global mutable state,
  no environment or bundle reads outside the app's `Configuration`.
- Seams are structs of `@Sendable` closures (`Capturing`, `Posting`, `Tailnet`, `Nearby`, a `Link`'s
  lanes, `Dial`, `PictureSink`). A protocol only with two real conformers. Decisions live in pure values beside them
  (`FrameSchedule`, `Admission`), so the rules are tested without hardware. Fakes live in the tests, and
  `EchoTestSupport` holds what several test targets share.
- Pure first: parsing, mapping, policy and presentation are functions of values. IO sits at the edge.
- Structured concurrency. An unstructured `Task` needs a comment starting `// Unstructured:` with its
  reason. One that lives with something is cancelled by its owner; a short one that runs to its end on its
  own, such as a hop to the main actor or a timer that only acts while what it serves still stands, says so
  in that comment. Three are left running on purpose because waiting for them is the bug: `ShieldedSend`'s
  send (Network traps on a send from a cancelled task), the loser of `withDeadline` (a dial slow to stop must
  not hold the deadline), and `Nearby.live`'s browse (a browse waiting on Local Network consent is slow to
  stop). Clocks are injected; no sleeps on the wall clock in tests.
- Shipped targets build with strict memory safety, so the compiler makes every unsafe expression say
  `unsafe`. That, `@unchecked Sendable` and `nonisolated(unsafe)` appear only in the files listed in
  `internal/scripts/unsafe-allowlist.txt`, each with a comment saying why it is safe.
- Typed errors (`throws(HostError)`). No `!`, `try!`, `try?` that hides a failure a person should see,
  or implicitly unwrapped optionals. An error's description is the sentence a person reads.
- Logging through the target's own internal `Log` only: `os.Logger` with the subsystem
  `dev.theiskaa.echo` and a category per area. No `print`, no `NSLog`. Never log what was typed, the
  clipboard, or a key.
- A short Apple-style doc comment on every public declaration.
- One chained call per line.

## The frame and input paths

- Never cancel a pending receive on a lane that stays in use: on QUIC it ends the stream. Each lane has one
  reader for the session's life; `Link.untilClosed()` notices the other Mac leaving without reading.
- A frame stays on one serial queue from capture to encode, and on one from decode to draw. It never
  touches the main actor.
- Pixels are never copied in our code: they move as `CVPixelBuffer` and `CMSampleBuffer`. Compressed
  bytes are copied once, into the message that leaves.
- The newest picture wins. Nothing on the frame path queues more than one frame; a new sample replaces
  a waiting one.
- Input is never behind video: its own lane, no `await` on the frame path between receiving an event
  and posting it.
- Keys go with exactly the modifiers that were sent. Input is posted to the session event tap only.
  Everything held is let go when the window stops being key, the session ends, or the Mac locks.
- A session can never click or type into Echo's own windows. Echo's window is left out of the picture while it shows
  another Mac, so no third Mac's screen goes on; the banner and the prompt are in it.

## Views

- A view is a function of an `Equatable` state struct and a `send` closure. `body` is layout: no
  domain `if`, no formatting, no `let` that decides.
- Presenters are pure: domain state in, UI state out, with tests.
- Tokens for every size, colour, radius, opacity and duration. No literal outside `DesignSystem`.
- Reusable pieces live in `Components` and take only design-system types.
- Every view has a preview from `PreviewStates`. Previews and preview states are `#if DEBUG`.

## Tests

- Swift Testing. Each test is named as a sentence: `@Test("a frame is not encoded while the window is
  full")`.
- A test exists only for a mistake it alone would catch. One test per rule, where the rule is decided.
- No network, Keychain, screen capture or real clock in the default tests. The two sessions are tested
  against each other in one process through the in-memory link.

## Checks

Run `internal/scripts/check.sh` before calling anything done. Every step runs even when one fails:

- `internal/scripts/tests/rules-test.sh`, proving every rule below fires on a file that breaks it;
- `internal/scripts/rules.sh`, the rules a compiler can't see: no outside package, the levels from the manifest,
  isolation settings on every target, imports in Wire and UI, banned calls (`print`, a `shared`
  singleton, `try!`, `AnyView`, `DispatchQueue.main`, sleeps) in sources and tests, a sentence name on
  every test, one chained call per line, one top-level type per file named after it, a reason above every
  unstructured `Task`, unsafe code only in allowed files and no stale entry, and no number but 0, 1 or 2
  in a view;
- `swift test` and a release build, warnings as errors;
- the icon tool's build;
- `swift format lint --strict` over the sources, tests and manifests.

A new rule joins `rules.sh` with a case in its self-test.

Without `internal/`, run the same checks but the rules:

```sh
swift test --package-path app
swift build -c release --package-path app -Xswiftc -warnings-as-errors
swift format lint --strict -rs app/Sources app/Tests app/Package.swift
```

Unit checks are not proof. A change a person can see or feel is run between two Macs before it is called done, and a
change that claims speed quotes the stats overlay or the probe: median and 95th percentile, on which link, before and
after.

## Signing and consent

- Echo.app is always signed with the same stable identity, never ad hoc, so macOS keeps Screen
  Recording and Accessibility across builds. The bundle ID stays `dev.theiskaa.echo`.
- Normal macOS consent only. Never change privacy settings, never type a password into a prompt, never
  click Allow for the person. Pairing is approved by the person at the Mac being shared.

## Scripts

The maintainers' scripts, in `internal/scripts/`:

- `internal/scripts/check.sh`: the gate above.
- `internal/scripts/build-app.sh`: builds and signs `dist/Echo.app`, with the provisioning profile in
  `internal/signing/` (or `ECHO_PROFILE`) and the certificate it names; without one (or `ECHO_PROFILE=none`), with
  the pinned Apple Development certificate the shared Mac's consent was first given to (`ECHO_SIGN_IDENTITY`, a SHA-1,
  picks another).
- `internal/scripts/install.sh`: quits the running copy and installs the build into `/Applications`.
- `internal/scripts/make-icon.sh`: draws `AppIcon.icns` from `AppIconArt`.
