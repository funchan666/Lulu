import SwiftUI

struct CheckInPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    @State private var rules = false
    var body: some View {
        let dates = library.mine.checkIns
        let done = dates.contains { Calendar.current.isDateInToday($0) }
        Page("Check-in journal") {
            Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day())).font(.title2.weight(.medium))
            Text("Check in once a day for 5 studio coins.").hint()
            Button(done ? "Checked in today" : "Check in") { library.checkIn() }.buttonStyle(ConsoleButton(filled: !done)).disabled(done)
            JournalMonth(dates: dates)
            FlowChoices {
                ActionLink("Listening level") { nav.push(.level) }
                ActionLink("Daily reminder") { nav.push(.reminders) }
                ActionLink(rules ? "Hide rules" : "Check-in rules") { rules.toggle() }
            }
            if rules { Text("One check-in per local calendar day adds 5 coins to your ledger. Each check-in and each completed take counts toward your next listening level.").hint() }
            let takes = library.mine.orders.values.reduce(0) { $0 + $1.history.count }
            SectionName("Listening level \(library.mine.listeningLevel)")
            Text("\(dates.count) check-ins · \(takes) completed takes").hint()
            Text("Every five check-ins or completed takes earns one level.").hint()
            ForEach(dates.reversed(), id: \.self) { date in
                HStack { Text(date.formatted(date: .long, time: .omitted)); Spacer(); Text("+5 coins").foregroundStyle(Ink.accent) }
                Divider().overlay(Ink.rule)
            }
        }
    }
}

struct StudioSettings: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var access: AccessDesk
    @EnvironmentObject private var nav: DeskNavigation
    @State private var pending: String?
    var body: some View {
        Page("Settings") {
            SectionName("Profile and privacy")
            VStack(spacing: 6) {
                RowAction(title: "Profile and visibility") { nav.push(.editProfile) }
                RowAction(title: "Privacy controls") { nav.push(.preferences) }
                RowAction(title: "Blocked people", detail: library.mine.blocks.count.formatted()) { nav.push(.blocked) }
                RowAction(title: "Account security") { nav.push(.security) }
            }
            SectionName("Preferences")
            VStack(spacing: 6) {
                RowAction(title: "Notifications") { nav.push(.reminders) }
                RowAction(title: "Storage") { nav.push(.storage) }
                RowAction(title: "Accounts on this device") { nav.push(.accounts) }
            }
            SectionName("Help and policies")
            VStack(spacing: 6) {
                RowAction(title: "About") { nav.push(.about) }
                RowAction(title: "Feedback drafts") { nav.push(.feedback) }
                RowAction(title: "Community rules") { nav.push(.policy(.rules)) }
                RowAction(title: "Privacy policy") { nav.push(.policy(.privacy)) }
                RowAction(title: "Terms of use") { nav.push(.policy(.terms)) }
            }
            SectionName("Account")
            FlowChoices {
                ActionLink("Sign out") { pending = "Sign out" }
                ActionLink("Delete local account") { pending = "Delete local account" }
            }
            if let pending {
                Text(pending == "Sign out" ? "Sign out and return to the entry screen?" : "Delete this account, private media, conversations, running orders and local wallet from this device? This cannot be undone.").hint()
                FlowChoices {
                    Button(pending) {
                        if pending == "Sign out" { access.signOut() }
                        else if let member = access.member { access.delete(member.id, from: library) }
                        self.pending = nil
                    }.buttonStyle(ConsoleButton())
                    ActionLink("Cancel") { self.pending = nil }
                }
            }
        }
    }
}

struct BlockedPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    var body: some View {
        Page("Blocked people") {
            if library.mine.blocks.isEmpty && (library.mine.reportedHosts ?? []).isEmpty { EmptyMessage(title: "Nobody is blocked", detail: "People you block from a profile appear here.") }
            ForEach((library.mine.reportedHosts ?? []).sorted(), id: \.self) { id in
                let name = lineup.list.hosts.first { $0.id == id }?.name ?? library.archive.members[id]?.card.name ?? id
                RowAction(title: name, detail: "Show reported profile again") { library.edit { $0.reportedHosts?.remove(id) } }
            }
            ForEach(library.mine.blocks.sorted(), id: \.self) { id in
                let name = lineup.list.hosts.first { $0.id == id }?.name ?? library.archive.members[id]?.card.name ?? id
                HStack { Text(name); Spacer(); ActionLink("Unblock") { library.edit { $0.blocks.remove(id) } } }
                Divider().overlay(Ink.rule)
            }
        }
    }
}

struct FeedbackPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @State private var message = ""
    @State private var topic = "Suggestion"
    @State private var owner: String?
    var body: some View {
        Page("Feedback drafts") {
            ChoiceStrip(options: ["Suggestion", "Account", "Playback", "Wallet", "Other"], choice: $topic)
            TextField("What would you like to tell us?", text: $message, axis: .vertical).lineLimit(3...8).entryStyle()
            Text("Feedback is saved privately on this device.").hint()
            Button("Save feedback") {
                let value = String(message.trimmed.prefix(1500))
                guard !value.isEmpty else { return }
                if library.edit({ $0.feedback.append(topic + " · " + value); $0.drafts["feedback.message"] = nil; $0.drafts["feedback.topic"] = nil }) { message = "" }
            }.buttonStyle(ConsoleButton()).disabled(message.trimmed.isEmpty)
            ForEach(Array(library.mine.feedback.enumerated().reversed()), id: \.offset) { record in
                Text(record.element); Divider().overlay(Ink.rule)
            }
        }.onAppear {
            owner = library.actorID
            message = library.mine.drafts["feedback.message"] ?? ""
            topic = library.mine.drafts["feedback.topic"] ?? "Suggestion"
        }.onDisappear {
            guard owner == library.actorID else { return }
            library.edit { $0.drafts["feedback.message"] = message.isEmpty ? nil : message; $0.drafts["feedback.topic"] = message.isEmpty ? nil : topic }
        }
    }
}
