import SwiftUI

/// One of the sidebar's rows as a button on its capsule, selected while its page shows. VoiceOver reads its words as
/// the button's, and says whether it is selected.
struct SidebarRow<Content: View>: View {
  let isSelected: Bool
  let choose: () -> Void
  let content: Content

  init(isSelected: Bool, choose: @escaping () -> Void, @ViewBuilder content: () -> Content) {
    self.isSelected = isSelected
    self.choose = choose
    self.content = content()
  }

  var body: some View {
    Button(action: choose) {
      content
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MainLayout.rowInset)
        .frame(height: MainLayout.rowHeight)
    }
    .buttonStyle(PillRowStyle(isSelected: isSelected))
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

#if DEBUG
  #Preview("Selected and not, light and dark") {
    HStack(spacing: 0) {
      ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
        VStack(spacing: MainLayout.rowGap) {
          SidebarRow(isSelected: true) {
          } content: {
            Text(String("Studio"))
          }
          SidebarRow(isSelected: false) {
          } content: {
            Text(String("isswork"))
          }
        }
        .padding(MainLayout.sidebarInset)
        .frame(width: MainLayout.sidebarWidth)
        .background(Palette.groundRecessed)
        .environment(\.colorScheme, scheme)
      }
    }
  }
#endif
