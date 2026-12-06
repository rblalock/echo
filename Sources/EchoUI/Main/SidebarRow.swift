import SwiftUI

/// One of a sidebar's rows as a button on its capsule, selected while its page shows: the main window's, or Settings'
/// at a height and inset of their own. VoiceOver reads its words as the button's, and says whether it is selected.
struct SidebarRow<Content: View>: View {
  let isSelected: Bool
  /// The row's height.
  let height: CGFloat
  /// Its content's inset inside the capsule.
  let inset: CGFloat
  let choose: () -> Void
  let content: Content

  init(
    isSelected: Bool,
    height: CGFloat = MainLayout.rowHeight,
    inset: CGFloat = MainLayout.rowInset,
    choose: @escaping () -> Void,
    @ViewBuilder content: () -> Content
  ) {
    self.isSelected = isSelected
    self.height = height
    self.inset = inset
    self.choose = choose
    self.content = content()
  }

  var body: some View {
    Button(action: choose) {
      content
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, inset)
        .frame(height: height)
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
