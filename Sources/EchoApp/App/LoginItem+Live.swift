import ServiceManagement

extension LoginItem {
  /// Open at Login as `SMAppService` records it for this app.
  static let live = LoginItem(
    isOn: {
      let status = SMAppService.mainApp.status
      return status == .enabled || status == .requiresApproval
    },
    set: { on in
      do {
        if on {
          try SMAppService.mainApp.register()
        } else {
          try SMAppService.mainApp.unregister()
        }
        return true
      } catch {
        Log.loginItem.error("Open at Login wasn't changed: \(String(describing: error), privacy: .public)")
        return false
      }
    },
    waits: { SMAppService.mainApp.status == .requiresApproval },
    openApproval: { SMAppService.openSystemSettingsLoginItems() }
  )
}
