import SwiftUI

struct SavedOrders: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    var body: some View {
        let all = library.mine.orders.values.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        Page("Running orders") {
            if all.isEmpty { EmptyMessage(title: "No running orders yet", detail: "Open a program and make a running order for your first rehearsal.") }
            ForEach(all) { order in
                RowAction(title: order.title, detail: order.started == nil ? "\(order.cues.count) cues" : "In rehearsal") { nav.push(.order(order.id)) }
            }
        }
    }
}

struct RundownPage: View {
    let id: String
    @EnvironmentObject private var library: StudioLibrary
    @State private var editor: RunningOrder.Cue?
    @State private var stopPrompt = false

    var body: some View {
        Page("Running order") {
            if let order = library.mine.orders[id] {
                Text(order.title).font(.title2.weight(.semibold))
                if let started = order.started, order.cues.indices.contains(order.position) {
                    let cue = order.cues[order.position]
                    SectionName("Cue \(order.position + 1) of \(order.cues.count)")
                    Text(cue.label).font(Ink.title(30))
                    TimelineView(.periodic(from: .now, by: 1)) { tick in
                        let spent = max(0, Int(tick.date.timeIntervalSince(order.cueStarted ?? started)))
                        Text("\(spent) s elapsed · \(cue.seconds) s planned").monospacedDigit().foregroundStyle(Ink.subtle)
                    }
                    Button(order.position == order.cues.count - 1 ? "Finish take" : "Next cue") {
                        revise { draft in
                            guard draft.started != nil, draft.position == order.position else { return }
                            if draft.position + 1 < draft.cues.count { draft.position += 1; draft.cueStarted = Date() }
                            else {
                                draft.history.append(.init(ended: Date(), elapsed: max(0, Int(Date().timeIntervalSince(started))), cueCount: draft.cues.count))
                                draft.position = 0; draft.started = nil; draft.cueStarted = nil
                            }
                        }
                    }.buttonStyle(ConsoleButton())
                    ActionLink(stopPrompt ? "Confirm end without saving" : "End this take") {
                        if stopPrompt { revise { $0.position = 0; $0.started = nil; $0.cueStarted = nil }; stopPrompt = false }
                        else { stopPrompt = true }
                    }
                    if stopPrompt { ActionLink("Continue rehearsal") { stopPrompt = false } }
                } else {
                    SectionName("Cues · \(order.cues.reduce(0) { $0 + $1.seconds }) s")
                    ForEach(Array(order.cues.enumerated()), id: \.element.id) { index, cue in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack { Text("\(index + 1). \(cue.label)").font(.headline); Spacer(); Text("\(cue.seconds) s").hint() }
                            FlowChoices {
                                ActionLink("Edit") { editor = cue }
                                if index > 0 { ActionLink("Move up") { revise { $0.cues.swapAt(index, index - 1) } } }
                                ActionLink("Remove") { revise { $0.cues.removeAll { $0.id == cue.id } } }
                            }
                        }
                        Divider().overlay(Ink.rule)
                    }
                    ActionLink("Add cue") { editor = .init(label: "", seconds: 30) }
                    Button("Start rehearsal") {
                        revise { guard !$0.cues.isEmpty, $0.started == nil else { return }; $0.started = Date(); $0.cueStarted = $0.started; $0.position = 0 }
                        stopPrompt = false
                    }.buttonStyle(ConsoleButton()).disabled(order.cues.isEmpty)
                }
                SectionName("Takes")
                if order.history.isEmpty { Text("Completed takes will appear here.").hint() }
                ForEach(order.history.reversed()) { take in
                    HStack { Text(take.ended.formatted(date: .abbreviated, time: .shortened)); Spacer(); Text("\(take.cueCount) cues · \(take.elapsed) s").hint() }
                }
            } else { EmptyMessage(title: "Order unavailable", detail: "Open a program to create another order.") }
        }.studioSheet(item: $editor) { cue in
            CueEditor(cue: cue) { changed in
                revise { draft in
                    guard draft.started == nil else { return }
                    if let i = draft.cues.firstIndex(where: { $0.id == changed.id }) { draft.cues[i] = changed }
                    else { draft.cues.append(changed) }
                }
            }
        }
    }

    @discardableResult private func revise(_ change: (inout RunningOrder) -> Void) -> Bool {
        library.edit { book in
            guard var order = book.orders[id] else { throw StudioIssue("This running order is unavailable.") }
            change(&order); book.orders[id] = order
        }
    }
}

private struct CueEditor: View {
    let cue: RunningOrder.Cue
    let save: (RunningOrder.Cue) -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var label: String
    @State private var seconds: String
    @State private var issue: String?
    init(cue: RunningOrder.Cue, save: @escaping (RunningOrder.Cue) -> Bool) {
        self.cue = cue; self.save = save
        _label = State(initialValue: cue.label); _seconds = State(initialValue: String(cue.seconds))
    }
    var body: some View {
        Page("Edit cue") {
            TextField("Cue name", text: $label).entryStyle()
            Text("Duration in seconds").hint()
            TextField("Seconds", text: $seconds).keyboardType(.numberPad).entryStyle()
            if let issue { Text(issue).hint() }
            Button("Save cue") {
                guard !label.trimmed.isEmpty, let duration = Int(seconds), (1...3600).contains(duration) else {
                    issue = "Add a cue name and a duration from 1 to 3,600 seconds."; return
                }
                if save(.init(id: cue.id, label: String(label.trimmed.prefix(90)), seconds: duration)) { dismiss() }
                else { issue = "This cue could not be saved. Try again." }
            }.buttonStyle(ConsoleButton())
        }.presentationDetents([.medium, .large])
    }
}
