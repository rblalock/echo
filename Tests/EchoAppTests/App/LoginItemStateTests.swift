import Testing

@testable import EchoApp

@MainActor
struct LoginItemStateTests {
  @Test("a change macOS refuses says so until the switch is where the person put it")
  func refused() {
    var on = false
    var takes = false
    let state = LoginItemState(
      LoginItem(
        isOn: { on },
        set: { wanted in
          if takes {
            on = wanted
          }
          return takes
        }
      )
    )
    state.set(true)
    #expect(state.failed)
    #expect(!state.isOn)
    on = true
    state.refresh()
    #expect(!state.failed)
    takes = true
    state.set(false)
    #expect(!state.failed)
    #expect(!state.isOn)
  }

  @Test("approval the person gives in System Settings shows at the next read")
  func approved() {
    var waits = true
    let state = LoginItemState(LoginItem(isOn: { true }, set: { _ in true }, waits: { waits }))
    #expect(state.waits)
    waits = false
    state.refresh()
    #expect(!state.waits)
  }
}
