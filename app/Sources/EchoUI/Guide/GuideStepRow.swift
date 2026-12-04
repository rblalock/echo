import SwiftUI

/// One step of the guide's checklist: a numbered mark and what to do, lit in the accent while it is the step to do
/// now, ticked once Echo saw it done, quiet while it comes later. VoiceOver reads it as one sentence.
struct GuideStepRow: View {
  let step: GuideStep

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
      mark
        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + GuideLayout.stepMarkLift }
      VStack(alignment: .leading, spacing: Typography.lineGap) {
        Text(step.text)
          .font(Typography.body)
          .foregroundStyle(step.state == .current ? HierarchicalShapeStyle.primary : .secondary)
        if let detail = step.detail {
          Text(detail)
            .font(Typography.caption)
            .foregroundStyle(.secondary)
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
    }
    .padding(Spacing.s)
    .background(
      RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
        .fill(step.state == .current ? Palette.accentSoft : Color.clear)
    )
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(step.accessibilityLabel)
  }

  @ViewBuilder private var mark: some View {
    switch step.state {
    case .done:
      Image(systemName: "checkmark.circle.fill")
        .resizable()
        .foregroundStyle(Palette.live)
        .frame(width: GuideLayout.stepMark, height: GuideLayout.stepMark)
    case .current:
      Text(step.number, format: .number)
        .font(Typography.callout)
        .foregroundStyle(Palette.onAccent)
        .frame(width: GuideLayout.stepMark, height: GuideLayout.stepMark)
        .background(Color.accentColor, in: Circle())
    case .later:
      Text(step.number, format: .number)
        .font(Typography.callout)
        .foregroundStyle(.secondary)
        .frame(width: GuideLayout.stepMark, height: GuideLayout.stepMark)
        .background(Palette.fill, in: Circle())
    }
  }
}

#if DEBUG
  #Preview("Done, current and later") {
    VStack(spacing: Spacing.xs) {
      ForEach(PreviewStates.guideAccessibilityDropped.steps) { GuideStepRow(step: $0) }
      ForEach(PreviewStates.guideAccessibility.steps.suffix(1)) { GuideStepRow(step: $0) }
    }
    .padding()
    .frame(width: GuideLayout.width)
  }

  #Preview("Done, current and later, dark") {
    VStack(spacing: Spacing.xs) {
      ForEach(PreviewStates.guideAccessibilityDropped.steps) { GuideStepRow(step: $0) }
      ForEach(PreviewStates.guideAccessibility.steps.suffix(1)) { GuideStepRow(step: $0) }
    }
    .padding()
    .frame(width: GuideLayout.width)
    .background(Palette.window)
    .preferredColorScheme(.dark)
  }
#endif
