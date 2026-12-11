import SwiftUI

struct CheckInPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rules = false
    @State private var today = Date.now

    var body: some View {
        let book = library.mine
        let done = book.checkIns.contains { Calendar.current.isDate($0, inSameDayAs: today) }
        Page("Check-in journal") {
            VStack(spacing: 0) {
                dailyReward(done: done)
                JournalMonth(dates: book.checkIns, today: today)
                    .padding(.horizontal, 14).padding(.vertical, 12)
            }.paperCard(radius: 18, edge: Ink.rule.opacity(0.6))

            Button { nav.push(.level) } label: {
                HStack(spacing: 12) {
                    StudioArt(name: "InboxMedal", fit: true)
                        .frame(width: 36, height: 44).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Listening level \(book.listeningLevel)").font(.headline)
                        ProgressView(value: Double(book.studioVisits % 5), total: 5)
                            .tint(Ink.lilac).accessibilityHidden(true)
                        Text(book.studioVisits % 5 == 4 ? "1 visit to level \(book.listeningLevel + 1)" : "\(5 - book.studioVisits % 5) visits to level \(book.listeningLevel + 1)")
                            .font(.footnote).foregroundStyle(Ink.subtle)
                    }
                    forward
                }.padding(.vertical, 8).contentShape(Rectangle())
            }.buttonStyle(PaperPress())
                .accessibilityElement(children: .combine)
                .accessibilityHint("Opens your check-ins and completed takes.")

            VStack(spacing: 0) {
                Button { nav.push(.reminders) } label: {
                    HStack(spacing: 10) {
                        StudioArt(name: "InboxBell", fit: true)
                            .frame(width: 22, height: 22).accessibilityHidden(true)
                        Text("Daily reminder").font(.subheadline.weight(.semibold))
                        Spacer()
                        forward
                    }.frame(minHeight: 48).contentShape(Rectangle())
                }.buttonStyle(PaperPress())
                Divider().overlay(Ink.rule)
                Button { rules.toggle() } label: {
                    HStack {
                        Text("Check-in rules").font(.subheadline)
                        Spacer()
                        forward.rotationEffect(.degrees(rules ? -90 : 90))
                    }.frame(minHeight: 46).contentShape(Rectangle())
                }.buttonStyle(PaperPress())
                    .accessibilityValue(rules ? "Expanded" : "Collapsed")
                if rules {
                    Text("Your first check-in each day earns 5 studio coins. Every five check-ins or completed takes earns a listening level.")
                        .hint().frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 14)
                }
            }.padding(.horizontal, 14).paperCard(radius: 14, edge: .clear)

            if !book.checkIns.isEmpty {
                SectionName("Check-in history")
                ForEach(book.checkIns.reversed(), id: \.self) { date in
                    HStack {
                        Text(date.formatted(date: .abbreviated, time: .omitted))
                        Spacer()
                        Text("+5 coins").fontWeight(.semibold).foregroundStyle(Ink.link)
                    }.font(.subheadline).accessibilityElement(children: .combine)
                    Divider().overlay(Ink.rule)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in today = .now }
        .onChange(of: scenePhase) { _, phase in if phase == .active { today = .now } }
    }

    private var forward: some View {
        Glyph(name: "back", size: 13).rotationEffect(.degrees(180))
    }

    private func dailyReward(done: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(today.formatted(.dateTime.weekday(.wide)))
                .font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.86))
            Text(today.formatted(.dateTime.month(.abbreviated).day()))
                .font(Ink.title(42)).foregroundStyle(.white)
            Group {
                if done {
                    Text("Checked in · +5 coins")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 14).frame(minHeight: 44)
                        .background(Ink.mediaShade.opacity(0.8), in: Capsule())
                } else {
                    Button {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { library.checkIn() }
                    } label: {
                        Text("Check in · +5 coins").font(.subheadline.bold())
                            .padding(.horizontal, 16).frame(minHeight: 44)
                            .foregroundStyle(Ink.mediaShade).background(.white, in: Capsule())
                    }.buttonStyle(PaperPress())
                }
            }.padding(.top, 12)
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background {
            GeometryReader { box in
                StudioArt(name: "CoinPress")
                    .frame(width: box.size.width, height: box.size.height).clipped()
                    .overlay {
                        LinearGradient(stops: [.init(color: Ink.mediaShade.opacity(0.96), location: 0),
                                               .init(color: Ink.mediaShade.opacity(0.75), location: 0.44),
                                               .init(color: .clear, location: 0.86)],
                                       startPoint: .leading, endPoint: .trailing)
                    }
            }.accessibilityHidden(true)
        }
    }
}

struct StudioSettings: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var access: AccessDesk
    @EnvironmentObject private var nav: DeskNavigation
    private enum AccountAction: Identifiable {
        case signOut, delete
        var id: Self { self }
    }
    @State private var pending: AccountAction?
    @State private var safety = false

    var body: some View {
        Page("Settings") {
            settingsGroup("Profile and privacy", [
                .init("Profile and visibility") { nav.push(.editProfile) },
                .init("Privacy controls") { nav.push(.preferences) },
                .init("Blocked people and rooms", value: (library.mine.blocks.count + (library.mine.blockedRooms?.count ?? 0)).formatted()) { nav.push(.blocked) },
                .init("Account security") { nav.push(.security) }
            ])
            settingsGroup("Preferences", [
                .init("Notifications") { nav.push(.reminders) },
                .init("Storage") { nav.push(.storage) }
            ])
            settingsGroup("Help and support", [
                .init("Safety and reports") { safety = true },
                .init("Contact support") { nav.push(.feedback) },
                .init("About") { nav.push(.about) }
            ])
            settingsGroup("Policies", [
                .init("Community rules") { nav.push(.policy(.rules)) },
                .init("Privacy policy") { nav.push(.policy(.privacy)) },
                .init("Terms of use") { nav.push(.policy(.terms)) }
            ])
            settingsGroup("Account", [
                .init("Saved accounts") { nav.push(.accounts) },
                .init("Sign out") { pending = .signOut },
                .init("Delete account", destructive: true) { pending = .delete }
            ])
            .disabled(access.working)
            if access.working {
                Text("Removing account data…").hint()
            }
        }
        .studioSheet(isPresented: $safety) { SafetyReports() }
        .studioSheet(item: $pending) { action in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(action == .signOut ? "Sign out?" : "Delete account?")
                        .font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Text(action == .signOut ? "You’ll return to the sign-in screen." : "This permanently deletes your public posts, account, private media, conversations and wallet.")
                        .font(.body).foregroundStyle(Ink.subtle)
                    Button {
                        pending = nil
                        if action == .signOut { access.signOut() }
                        else if let member = access.member { access.delete(member.id) }
                    } label: {
                        Text(action == .signOut ? "Confirm sign out" : "Permanently delete account")
                            .frame(maxWidth: .infinity)
                    }.buttonStyle(ConsoleButton())
                    Button { pending = nil } label: {
                        Text("Cancel").font(.body.weight(.semibold)).foregroundStyle(Ink.link)
                            .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(PaperPress())
                }
                .padding(20)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .foregroundStyle(Ink.text)
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    private struct SettingItem: Identifiable {
        let title: String
        let value: String?
        let destructive: Bool
        let action: () -> Void
        var id: String { title }

        init(_ title: String, value: String? = nil, destructive: Bool = false, action: @escaping () -> Void) {
            self.title = title
            self.value = value
            self.destructive = destructive
            self.action = action
        }
    }

    private func settingsGroup(_ title: String, _ items: [SettingItem]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Ink.subtle)
                .accessibilityAddTraits(.isHeader).padding(.leading, 12)
            VStack(spacing: 0) {
                ForEach(items) { item in
                    if item.id != items.first?.id {
                        Divider().overlay(Ink.rule.opacity(0.55)).padding(.leading, 14)
                            .accessibilityHidden(true)
                    }
                    Button(action: item.action) {
                        HStack(spacing: 12) {
                            Text(item.title).font(.body)
                                .foregroundStyle(item.destructive ? Color.red : Ink.text)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            if let value = item.value {
                                Text(value).font(.subheadline.monospacedDigit()).foregroundStyle(Ink.subtle)
                            }
                            StudioArt(name: "back", collection: .controls, template: true, fit: true)
                                .frame(width: 9, height: 12).rotationEffect(.degrees(180))
                                .foregroundStyle(Ink.subtle.opacity(0.65)).accessibilityHidden(true)
                        }
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .frame(minHeight: 46).contentShape(Rectangle())
                    }.buttonStyle(PaperPress())
                }
            }
            .background(Ink.panel, in: RoundedRectangle(cornerRadius: 14))
        }
    }
}

struct BlockedPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @State private var remote: [CommunityPublishing.RemoteBlock] = []
    @State private var busy = false
    @State private var issue: String?
    private var blocked: Set<String> { library.mine.blocks.union(remote.map { "publisher." + $0.peer.uuidString.lowercased() }) }
    var body: some View {
        Page("Blocked people and rooms") {
            if let rooms = library.mine.blockedRooms, !rooms.isEmpty {
                SectionName("Blocked rooms")
                ForEach(rooms.keys.sorted(), id: \.self) { key in
                    RowAction(title: rooms[key] ?? key, detail: "Unblock room") {
                        library.edit { $0.blockedRooms?.removeValue(forKey: key) }
                    }
                }
            }
            if let issue { Text(issue).hint() }
            if blocked.isEmpty && (library.mine.blockedRooms ?? [:]).isEmpty && (library.mine.reportedHosts ?? []).isEmpty { EmptyMessage(title: "Nobody is blocked", detail: "People you block from a profile appear here.") }
            ForEach((library.mine.reportedHosts ?? []).sorted(), id: \.self) { id in
                let name = lineup.list.hosts.first { $0.id == id }?.name ?? library.archive.members[id]?.card.name ?? id
                RowAction(title: name, detail: "Show reported profile again") { library.edit { $0.reportedHosts?.remove(id) } }
            }
            ForEach(blocked.sorted(), id: \.self) { id in
                let remoteName = remote.first { "publisher." + $0.peer.uuidString.lowercased() == id }?.name
                let name = remoteName ?? lineup.list.hosts.first { $0.id == id }?.name ?? library.archive.members[id]?.card.name ?? "Blocked creator"
                HStack { Text(name); Spacer(); ActionLink("Unblock") {
                    busy = true
                    Task {
                        defer { busy = false }
                        do {
                            try await library.setSafetyBlock(id, blocked: false)
                            remote.removeAll { "publisher." + $0.peer.uuidString.lowercased() == id }
                        } catch { issue = error.localizedDescription }
                    }
                }.disabled(busy) }
                Divider().overlay(Ink.rule)
            }
        }.task(id: library.actorID) {
            guard let account = library.actorID else { return }
            do { let items = try await CommunityPublishing.blockedCreators(account: account); if library.actorID == account { remote = items } }
            catch { issue = error.localizedDescription }
        }
    }
}

struct FeedbackPage: View {
    @Environment(\.openURL) private var openURL
    @State private var mailUnavailable = false
    @EnvironmentObject private var library: StudioLibrary
    @State private var message = ""
    @State private var topic = "Suggestion"
    @State private var owner: String?
    var body: some View {
        Page("Contact support") {
            ChoiceStrip(options: ["Suggestion", "Account", "Playback", "Wallet", "Other"], choice: $topic)
            TextField("What would you like to tell us?", text: $message, axis: .vertical).lineLimit(3...8).entryStyle()
            Text("Open your email app to review and send your message.").hint()
            Button("Compose email") { compose(topic + " · " + message.trimmed) }
                .buttonStyle(ConsoleButton()).disabled(message.trimmed.isEmpty)
            if mailUnavailable {
                Text("Email could not open. Send your message to " + SafetyContact.email + ".")
                    .hint().textSelection(.enabled)
            }
            ActionLink("Save draft") {
                let value = message.trimmed
                guard !value.isEmpty else { return }
                if library.edit({ $0.feedback.append(topic + " · " + value); $0.drafts["feedback.message"] = nil; $0.drafts["feedback.topic"] = nil }) { message = "" }
            }.disabled(message.trimmed.isEmpty)
            if !library.mine.feedback.isEmpty { SectionName("Saved drafts") }
            ForEach(Array(library.mine.feedback.enumerated().reversed()), id: \.offset) { record in
                Text(record.element).textSelection(.enabled)
                ActionLink("Email this draft") { compose(record.element) }
                Divider().overlay(Ink.rule)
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
    private func compose(_ body: String) {
        mailUnavailable = false
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = SafetyContact.email
        parts.queryItems = [URLQueryItem(name: "subject", value: "Lulu feedback"), URLQueryItem(name: "body", value: body)]
        guard let url = parts.url else { mailUnavailable = true; return }
        openURL(url) { opened in mailUnavailable = !opened }
    }
}

private struct SafetyReports: View {
    @EnvironmentObject private var library: StudioLibrary
    @State private var receipts: [CommunityPublishing.Receipt] = []
    @State private var receiptRequest = UUID()
    @State private var problem: String?
    @State private var loading = true
    var body: some View {
        Page("Safety and reports") {
            SafetyContact()
            SectionName("Your reports")
            if loading && receipts.isEmpty { ResourceActivity("Loading reports…") }
            else if let problem {
                Text(problem).hint()
                ActionLink("Retry") { Task { await refresh() } }
            } else if receipts.isEmpty { Text("You haven’t submitted any reports.").hint() }
            ForEach(receipts) { receipt in
                VStack(alignment: .leading, spacing: 5) {
                    Text(receipt.category).font(.headline)
                    Text(receipt.label).foregroundStyle(Ink.link)
                    Text(receipt.ticket.uuidString).font(.caption).textSelection(.enabled)
                }.padding(12).frame(maxWidth: .infinity, alignment: .leading).paperCard()
            }
        }.task(id: library.actorID) { await refresh() }.refreshable { await refresh() }
    }
    private func refresh() async {
        guard let account = library.actorID else { return }
        let ticket = UUID()
        receiptRequest = ticket
        loading = true
        problem = nil
        defer { if ticket == receiptRequest { loading = false } }
        do {
            let rows = try await CommunityPublishing.receipts(account: account)
            guard !Task.isCancelled, ticket == receiptRequest, library.actorID == account else { return }
            receipts = rows
        } catch {
            guard !Task.isCancelled, ticket == receiptRequest, library.actorID == account else { return }
            problem = error.localizedDescription
        }
    }
}
