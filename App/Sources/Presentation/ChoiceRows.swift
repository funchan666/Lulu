import SwiftUI

struct PreferenceLine: View {
    let title: String
    let enabled: Bool
    let change: () -> Void
    var body: some View {
        Button(action: change) {
            HStack { Text(title); Spacer(); Text(enabled ? "On" : "Off").font(.subheadline.bold()).foregroundStyle(Ink.apricot) }
                .frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityValue(enabled ? "On" : "Off")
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
