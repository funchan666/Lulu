import SwiftUI

struct BirthdayEntry: View {
    @Binding var value: String
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    private var formatter: DateFormatter {
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian); formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }
    var body: some View {
        Page("Birthday") {
            DatePicker("Choose a date", selection: $date, in: ...Date(), displayedComponents: .date)
                .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity).accessibilityLabel("Birthday")
            FlowChoices {
                Button("Use this date") { value = formatter.string(from: date); dismiss() }.buttonStyle(ConsoleButton())
                ActionLink("Clear birthday") { value = ""; dismiss() }
                ActionLink("Cancel") { dismiss() }
            }
        }.onAppear { if let saved = formatter.date(from: value) { date = min(saved, Date()) } }
    }
}
