import SwiftUI

struct JournalMonth: View {
    let dates: [Date]
    let today: Date
    @State private var offset = 0
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var cellHeight: CGFloat = 33

    private var calendar: Calendar {
        var value = Calendar.current
        value.firstWeekday = 2
        return value
    }

    var body: some View {
        let cal = calendar
        let startOfToday = cal.startOfDay(for: today)
        let anchor = cal.dateInterval(of: .month, for: startOfToday)?.start ?? startOfToday
        let first = cal.date(byAdding: .month, value: offset, to: anchor) ?? anchor
        let count = cal.range(of: .day, in: .month, for: first)?.count ?? 0
        let leading = (cal.component(.weekday, from: first) + 7 - cal.firstWeekday) % 7
        let recorded = Set(dates.map { cal.startOfDay(for: $0) })
        let total = recorded.filter { cal.isDate($0, equalTo: first, toGranularity: .month) }.count
        VStack(alignment: .leading, spacing: 10) {
            let header = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 4))
            header {
                Text(first.formatted(.dateTime.month(.wide).year()))
                    .font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 0) {
                    monthButton(previous: true)
                    monthButton(previous: false)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 2), count: 7), spacing: 4) {
                ForEach(0..<7, id: \.self) { day in
                    let index = (day + cal.firstWeekday - 1) % 7
                    Text(cal.veryShortStandaloneWeekdaySymbols[index])
                        .font(.caption.weight(.medium)).foregroundStyle(Ink.subtle)
                        .padding(.bottom, 3).accessibilityHidden(true)
                }
                ForEach(0..<(leading + count), id: \.self) { cell in
                    if cell < leading {
                        Color.clear.frame(height: cellHeight).accessibilityHidden(true)
                    } else if let date = cal.date(byAdding: .day, value: cell - leading, to: first) {
                        dayCell(cell - leading + 1, date: date, checked: recorded.contains(date),
                                isToday: date == startOfToday, future: date > startOfToday)
                    }
                }
            }
            Divider().overlay(Ink.rule)
            ViewThatFits(in: .horizontal) {
                HStack {
                    monthSummary(total)
                    Spacer(minLength: 8)
                    if offset != 0 { returnToToday }
                }
                VStack(alignment: .leading, spacing: 4) {
                    monthSummary(total)
                    if offset != 0 { returnToToday }
                }
            }
        }
    }

    private func dayCell(_ day: Int, date: Date, checked: Bool, isToday: Bool, future: Bool) -> some View {
        Text(day.formatted())
            .font(.subheadline.monospacedDigit().weight(isToday || checked ? .bold : .regular))
            .lineLimit(1).minimumScaleFactor(0.65)
            .frame(maxWidth: cellHeight, minHeight: cellHeight)
            .foregroundStyle(checked ? Ink.mediaShade : (future ? Ink.subtle : Ink.text))
            .background { if checked { Circle().fill(Ink.lilac) } }
            .overlay { if isToday { Circle().strokeBorder(checked ? Ink.mediaShade : Ink.lilac, lineWidth: 1.5).padding(2) } }
            .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
            .accessibilityValue([isToday ? "Today" : nil, checked ? "Checked in" : nil].compactMap { $0 }.joined(separator: ", "))
    }

    private func monthButton(previous: Bool) -> some View {
        Button { offset += previous ? -1 : 1 } label: {
            Glyph(name: "back", size: 14).rotationEffect(.degrees(previous ? 0 : 180))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }.buttonStyle(PaperPress()).accessibilityLabel(previous ? "Previous month" : "Next month")
    }

    private func monthSummary(_ total: Int) -> some View {
        Text(total == 1 ? "1 day checked in" : "\(total) days checked in")
            .font(.footnote.weight(.medium)).foregroundStyle(Ink.subtle)
    }

    private var returnToToday: some View {
        Button { offset = 0 } label: {
            Text("This month").font(.footnote.bold()).foregroundStyle(Ink.link)
                .frame(minHeight: 44)
        }.buttonStyle(PaperPress())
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
            ProgressView(value: Double(progress), total: 5).tint(Ink.accent).accessibilityLabel("Progress to next level")
            Text("\(5 - progress) more visits to level \(book.listeningLevel + 1).").hint()
            RowAction(title: "Check-in journal") { nav.push(.checkIn) }
            RowAction(title: "My running orders") { nav.push(.orders) }
        }
    }
}
