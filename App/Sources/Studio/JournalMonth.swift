import SwiftUI

struct JournalMonth: View {
    let dates: [Date]
    @State private var offset = 0
    private var calendar: Calendar { var value = Calendar.current; value.firstWeekday = 2; return value }
    var body: some View {
        let cal = calendar
        let today = cal.startOfDay(for: Date())
        let anchor = cal.dateInterval(of: .month, for: today)?.start ?? today
        let first = cal.date(byAdding: .month, value: offset, to: anchor) ?? anchor
        let count = cal.range(of: .day, in: .month, for: first)?.count ?? 0
        let leading = (cal.component(.weekday, from: first) + 7 - cal.firstWeekday) % 7
        let recorded = Set(dates.map { cal.startOfDay(for: $0) })
        VStack(alignment: .leading, spacing: 6) {
            Text(first.formatted(.dateTime.month(.wide).year())).font(.headline)
            FlowChoices {
                ActionLink("Previous month") { offset -= 1 }
                if offset != 0 { ActionLink("This month") { offset = 0 } }
                ActionLink("Next month") { offset += 1 }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 7), spacing: 5) {
                ForEach(0..<7, id: \.self) { day in Text(cal.veryShortStandaloneWeekdaySymbols[(day + cal.firstWeekday - 1) % 7]).font(.caption).foregroundStyle(Ink.subtle) }
                ForEach(0..<(leading + count), id: \.self) { cell in
                    if cell < leading { Color.clear.accessibilityHidden(true) }
                    else if let date = cal.date(byAdding: .day, value: cell - leading, to: first) {
                        let checked = recorded.contains(date)
                        Text("\(cell - leading + 1)").font(.subheadline.monospacedDigit()).frame(maxWidth: .infinity, minHeight: 30)
                            .foregroundStyle(checked ? Ink.ground : Ink.paper)
                            .background(checked ? Ink.apricot : Ink.ground, in: RoundedRectangle(cornerRadius: 4))
                            .accessibilityLabel(date.formatted(date: .long, time: .omitted) + (checked ? ", checked in" : ", no check-in"))
                    }
                }
            }
        }
    }
}

struct LevelPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    var body: some View {
        let book = library.mine
        let progress = book.studioVisits % 5
        Page("Listening level") {
            Text("Level \(book.listeningLevel)").font(Ink.title(40))
            Text("\(book.checkIns.count) check-ins · \(book.studioVisits - book.checkIns.count) completed takes").hint()
            ProgressView(value: Double(progress), total: 5).tint(Ink.apricot).accessibilityLabel("Progress to next level")
            Text("\(5 - progress) more visits to level \(book.listeningLevel + 1).").hint()
            RowAction(title: "Check-in journal") { nav.push(.checkIn) }
            RowAction(title: "My running orders") { nav.push(.orders) }
        }
    }
}
