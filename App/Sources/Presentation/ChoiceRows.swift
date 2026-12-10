import SwiftUI

struct PreferenceLine: View {
    let title: String
    let enabled: Bool
    let change: () -> Void
    var body: some View {
        Button(action: change) {
            HStack(spacing: 12) {
                Text(title).multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Text(enabled ? "On" : "Off").font(.subheadline.bold())
                    .foregroundStyle(enabled ? Ink.onAccent : Ink.text)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(enabled ? Ink.accent : Ink.selected, in: Capsule())
                    .accessibilityHidden(true)
            }.padding(.horizontal, 14).padding(.vertical, 6).frame(minHeight: 48)
                .paperCard(radius: 13).contentShape(Rectangle())
        }.buttonStyle(PaperPress()).accessibilityValue(enabled ? "On" : "Off")
    }
}

struct NumberAdjuster: View {
    let title: String
    @Binding var value: Int
    let bounds: ClosedRange<Int>
    var body: some View {
        FlowChoices(spacing: 10) {
            Text(title).font(.subheadline)
            ActionLink("−") { value = max(bounds.lowerBound, value - 1) }
                .disabled(value <= bounds.lowerBound).accessibilityLabel("Decrease " + title)
            Text("\(value)").monospacedDigit()
            ActionLink("+") { value = min(bounds.upperBound, value + 1) }
                .disabled(value >= bounds.upperBound).accessibilityLabel("Increase " + title)
        }
    }
}
