import SwiftUI

struct LettersPage: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var nav: DeskNavigation
    @State private var query = ""
    @State private var section = "Messages"
    @State private var managing = false
    @State private var chosen: Set<String> = []
    @State private var confirming = false
    var body: some View {
        let people = library.hosts(in: lineup.list)
        let friends = people.filter { library.mutual($0.id) && (query.trimmed.isEmpty || $0.name.localizedCaseInsensitiveContains(query.trimmed)) }
        let unread = library.mine.events.filter { !$0.read && ($0.actor.map { !library.hasBlock($0) } ?? true) }.count
        let peers = people.compactMap { host -> (HostCard, DeskLetter)? in
            let letters = library.visibleLetters(with: host.id)
            guard let last = letters.last, last.sent > (library.mine.clearedThrough?[host.id] ?? .distantPast), query.trimmed.isEmpty || host.name.localizedCaseInsensitiveContains(query.trimmed) ||
                    letters.contains(where: { $0.body.localizedCaseInsensitiveContains(query.trimmed) }) else { return nil }
            return (host, last)
        }.sorted { $0.1.sent > $1.1.sent }
        Page("Chat", back: false) {
            TabHeading(title: "Messages") {
                GlyphButton(name: "save", label: "Photo album") { nav.push(.album) }
                if section == "Messages" && (!peers.isEmpty || managing) {
                    ActionLink(managing ? "Done" : "Manage") { managing.toggle(); chosen = []; confirming = false }
                }
            }
            TabSearchField(prompt: section == "Messages" ? "Search conversations" : "Search connections", query: $query)
            let rail = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 8))
            rail {
                inboxTile("InboxBell", "Notices", Ink.violet, .notices, unread: unread)
                inboxTile("InboxFriends", "Friends", Ink.cobalt, .relations("Friends"))
            }
            if query.trimmed.isEmpty && !managing && section == "Messages" {
                let rooms = library.programs(in: lineup.list).filter {
                    $0.kind == .booth && library.mine.follows.contains($0.hostID) && library.matchesDiscoveryHost($0, in: lineup.list)
                }
                roomInvitation(rooms.first)
            }
            HStack {
                ChoiceStrip(options: ["Messages", "People"], choice: $section)
            }
            if section == "Messages" {
                if managing {
                    let visible = Set(peers.map { $0.0.id })
                    FlowChoices {
                        ActionLink("Select visible") { chosen.formUnion(visible); confirming = false }
                        ActionLink("Mark read") {
                            let ids = chosen.flatMap { library.visibleLetters(with: $0) }.filter { $0.to == library.actorID }.map(\.id)
                            library.edit { $0.lettersRead.formUnion(ids) }
                        }.disabled(chosen.isEmpty)
                        ActionLink(confirming ? "Confirm clear" : "Clear selected") {
                            if confirming {
                                if library.clearConversations(chosen) { chosen = []; confirming = false; managing = false }
                            } else { confirming = true }
                        }.disabled(chosen.isEmpty)
                    }
                    if confirming { Text("Hide these conversations from your list? You can reopen their history from the person’s profile. New messages bring them back.").hint() }
                }
                if peers.isEmpty { emptyInbox() }
                ForEach(peers, id: \.0.id) { host, last in
                    Button {
                        if managing {
                            if !chosen.insert(host.id).inserted { chosen.remove(host.id) }; confirming = false
                        } else { nav.openChat(with: host.id, in: library) }
                    } label: {
                        HStack(spacing: 12) {
                            if managing { Text(chosen.contains(host.id) ? "Selected" : "Select").font(.caption).foregroundStyle(Ink.link) }
                            HostPortrait(host: host)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(host.name).font(.headline)
                                Text(last.body.isEmpty ? "Media attachment" : last.body).font(.subheadline).foregroundStyle(Ink.subtle).lineLimit(2)
                            }
                            Spacer()
                            let count = library.visibleLetters(with: host.id).filter { $0.to == library.actorID && !library.mine.lettersRead.contains($0.id) }.count
                            VStack(alignment: .trailing, spacing: 7) {
                                Text(last.sent, format: .dateTime.month(.abbreviated).day()).font(.caption2).foregroundStyle(Ink.subtle)
                                if count > 0 {
                                    Text(count.formatted()).font(.caption.bold()).padding(.horizontal, 7).padding(.vertical, 3)
                                        .foregroundStyle(Ink.onAccent).background(Ink.accent, in: Capsule())
                                        .accessibilityLabel("\(count) unread")
                                }
                            }
                        }.padding(.vertical, 8).padding(.horizontal, 5)
                            .background(managing && chosen.contains(host.id) ? Ink.selected : Color.clear, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(alignment: .bottom) { Divider().overlay(Ink.rule.opacity(0.55)) }
                            .contentShape(Rectangle())
                    }.buttonStyle(PaperPress())
                }
            } else {
                if query.trimmed.isEmpty { peopleToExplore(people, excluding: Set(friends.map(\.id))) }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: typeSize.isAccessibilitySize ? 1 : 3), spacing: 10) {
                    shortcut("search", "Find people", .search)
                    shortcut("radio", "News", .bulletin("index"))
                    shortcut("save", "Album", .album)
                }.padding(.vertical, 4)
                if !query.trimmed.isEmpty && friends.isEmpty {
                    EmptyMessage(title: "No matching connections", detail: "Try another name, or find people in the directory.")
                }
                RowAction(title: "Connections", detail: "\(people.filter { library.mutual($0.id) }.count) mutual") { nav.push(.relations("Friends")) }
                if !friends.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 15) {
                            ForEach(friends) { person in
                                Button { nav.openChat(with: person.id, in: library) } label: {
                                    VStack { HostPortrait(host: person); Text(person.name).font(.caption) }
                                }.buttonStyle(PaperPress())
                            }
                        }
                    }.scrollIndicators(.hidden)
                }
                let friendIDs = Set(friends.map(\.id))
                let friendRooms = library.programs(in: lineup.list).filter { friendIDs.contains($0.hostID) && ($0.kind == .stage || $0.kind == .booth) }
                if !friendRooms.isEmpty {
                    SectionName("Friends’ rooms")
                    ForEach(friendRooms) { ProgramRow(program: $0) }
                }
            }

        }
    }
    @ViewBuilder private func emptyInbox() -> some View {
        if query.trimmed.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 14) {
                    Glyph(name: "messages", size: 36)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Start a conversation").font(.system(.title3, design: .rounded).bold())
                        Text("Follow each other to start a private chat.")
                            .font(.subheadline).foregroundStyle(Ink.subtle)
                    }
                }
                Button("Find people") { nav.push(.search) }.buttonStyle(ConsoleButton())
            }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
                .paperCard(radius: 12, edge: .clear)
        } else {
            EmptyMessage(title: "No matches", detail: "Try another name or a word from a message.")
            ActionLink("Clear search") { query = "" }
        }
    }

    @ViewBuilder private func peopleToExplore(_ people: [HostCard], excluding existing: Set<String>) -> some View {
        let suggested = people.filter { !existing.contains($0.id) && $0.id != library.actorID && !library.hasBlock($0.id) }
        if !suggested.isEmpty {
            SectionName("People to explore")
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(suggested.prefix(8)) { person in
                        Button { nav.push(.host(person.id)) } label: {
                            VStack(spacing: 7) {
                                HostPortrait(host: person, size: 52)
                                Text(person.name).font(.caption.weight(.semibold)).lineLimit(2)
                            }.frame(width: typeSize.isAccessibilitySize ? 116 : 76)
                        }.buttonStyle(PaperPress())
                    }
                }
            }.scrollIndicators(.hidden)
        }
    }

    private func roomInvitation(_ room: Program?) -> some View {
        let host = room.flatMap { library.host($0.hostID, in: lineup.list) }
        let title = room?.title ?? "Explore voice rooms"
        let detail = host.map { "Hosted by " + $0.name } ?? room?.roomTopic ?? "Browse by topic or host."
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button {
            if let room { nav.push(.room(room.id)) } else { nav.tab = .rooms }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                if room != nil {
                    Text("Room from a host you follow")
                        .font(.caption.weight(.semibold)).foregroundStyle(Ink.lilac)
                }
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text(title).font(Ink.sectionHeading)
                    Glyph(name: "back", size: 12)
                        .rotationEffect(.degrees(180))
                        .flipsForRightToLeftLayoutDirection(true)
                }
                Text(detail).font(Ink.supporting).foregroundStyle(.white.opacity(0.86))
            }
            .foregroundStyle(.white)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 16)
            .padding(.leading, 18)
            .padding(.trailing, typeSize.isAccessibilitySize ? 18 : 68)
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
            .background {
                GeometryReader { bounds in
                    ZStack(alignment: .trailing) {
                        Ink.mediaShade
                        StudioArt(name: "RooftopRoom")
                            .frame(width: bounds.size.width * 0.48, height: bounds.size.height)
                            .clipped()
                            .mask {
                                LinearGradient(stops: [
                                    .init(color: .clear, location: 0),
                                    .init(color: .black.opacity(0.36), location: 0.38),
                                    .init(color: .black, location: 1)
                                ], startPoint: .leading, endPoint: .trailing)
                            }
                            .opacity(typeSize.isAccessibilitySize ? 0.35 : 0.92)
                    }
                }
                .accessibilityHidden(true)
            }
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(PaperPress())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, detail].joined(separator: ". "))
        .accessibilityHint(room == nil ? "Opens the room directory." : "Opens this room.")
    }

    private func inboxTile(_ art: String, _ title: String, _ tint: Color, _ route: DeskPage, unread: Int = 0) -> some View {
        Button { nav.push(route) } label: {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 3))
            layout {
                StudioArt(name: art, fit: true).frame(width: 40, height: 36)
                    .accessibilityHidden(true)
                Text(title).font(.caption.weight(.bold))
            }
            .padding(.horizontal, 8).padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 62)
            .foregroundStyle(.white)
            .background {
                let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
                shape.fill(tint)
                    .overlay {
                        shape.fill(LinearGradient(colors: [.clear, Ink.mediaShade.opacity(0.50)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
            }
            .overlay(alignment: .topTrailing) {
                if unread > 0 {
                    Text(unread > 99 ? "99+" : String(unread)).font(.caption2.bold()).monospacedDigit()
                        .foregroundStyle(Ink.onAccent).padding(.horizontal, 5).padding(.vertical, 2)
                        .background(Ink.lilac, in: Capsule()).padding(4)
                        .accessibilityHidden(true).allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
        }.buttonStyle(PaperPress()).accessibilityLabel(title)
            .accessibilityValue(unread > 0 ? "\(unread) unread" : "")
    }

    private func shortcut(_ icon: String, _ title: String, _ page: DeskPage) -> some View {
        Button { nav.push(page) } label: {
            VStack(spacing: 7) {
                Glyph(name: icon, size: 23).frame(width: 40, height: 40)
                    .foregroundStyle(Ink.link).background(Ink.panel, in: Circle())
                Text(title).font(.caption.weight(.medium))
            }
                .foregroundStyle(Ink.text).frame(maxWidth: .infinity, minHeight: 52).contentShape(Rectangle())
        }.buttonStyle(PaperPress())
    }

}

struct StudioNotices: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    @State private var clearing = false
    var body: some View {
        let events = library.mine.events.filter { $0.actor.map { !library.hasBlock($0) } ?? true }
        Page("Activity") {
            RowAction(title: "Studio news") { nav.push(.bulletin("index")) }
            if events.isEmpty { EmptyMessage(title: "Nothing new", detail: "Your check-ins and new followers appear here.") }
            if events.contains(where: { !$0.read }) {
                ActionLink("Mark all as read") {
                    library.edit { book in for i in book.events.indices { book.events[i].read = true } }
                }
            }
            if !events.isEmpty {
                ActionLink(clearing ? "Confirm clear activity" : "Clear activity") {
                    if clearing { library.edit { $0.events.removeAll() }; clearing = false } else { clearing = true }
                }
                if clearing { ActionLink("Cancel") { clearing = false } }
            }
            ForEach(events.reversed()) { event in
                Button {
                    if !event.read { library.edit { book in if let i = book.events.firstIndex(where: { $0.id == event.id }) { book.events[i].read = true } } }
                    nav.push(.bulletin(event.id.uuidString))
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        StudioArt(name: "InboxBell", fit: true).frame(width: 30, height: 34)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(event.text).font(.subheadline.weight(event.read ? .regular : .semibold))
                            Text(event.date.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption).foregroundStyle(Ink.subtle)
                        }
                        Spacer(minLength: 0)
                        if !event.read {
                            Text("New").font(.caption2.bold()).foregroundStyle(Ink.link)
                                .padding(.horizontal, 6).padding(.vertical, 3).background(Ink.selected, in: Capsule())
                        }
                    }.padding(13).multilineTextAlignment(.leading).paperCard(radius: 14, edge: .clear)
                        .contentShape(Rectangle())
                }.buttonStyle(PaperPress())
            }
        }
    }
}

struct ConversationPage: View {
    let peer: String
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var nav: DeskNavigation
    @State private var draft = ""
    @State private var incoming = false
    @State private var openedBy: String?
    @State private var writer: Task<Void, Never>?
    @State private var picked: PickedMedia?
    @FocusState private var composing: Bool
    @State private var chatOptions = false
    @State private var expanded = false
    @State private var phrases = false
    @State private var emoji = false
    @State private var reporting: ReportTarget?
    @State private var blocking = false
    @State private var sending = false
    @EnvironmentObject private var playback: PlaybackDesk
    @Environment(\.scenePhase) private var phase
    var body: some View {
        let host = library.host(peer, in: lineup.list)
        let letters = library.visibleLetters(with: peer)
        VStack(spacing: 0) {
            ScrollViewReader { scroll in
                Page(host?.name ?? "Conversation") {
                    if let host {
                        Text(host.name).font(.headline).lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        GlyphButton(name: "feed", label: "Video call") {
                            composing = false
                            nav.requestContact(.video, with: peer, in: library)
                        }
                        ActionLink("Options") { chatOptions = true }
                    }
                } content: {
                    if let host {
                        Button { nav.push(.host(peer)) } label: {
                            HStack(spacing: 12) {
                                HostPortrait(host: host, size: 50)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(host.name).font(.headline)
                                    let subtitle = [host.region, host.language].filter { !$0.isEmpty }.joined(separator: " · ")
                                    Text(subtitle.isEmpty ? "View profile" : subtitle).font(.caption).foregroundStyle(Ink.subtle)
                                }
                                Spacer(minLength: 4)
                                Glyph(name: "back", size: 13).rotationEffect(.degrees(180))
                            }.padding(13).multilineTextAlignment(.leading).paperCard(radius: 15, edge: .clear)
                        }.buttonStyle(PaperPress())
                        if letters.isEmpty { EmptyMessage(title: "Start a conversation", detail: "Write a note below. Your unsent text stays in this chat.") }
                        ForEach(letters) { letter in
                            let mine = letter.from == library.actorID
                            VStack(alignment: mine ? .trailing : .leading, spacing: 4) {
                                if let media = letter.attachment { PrivateMedia(attachment: media, height: 170) }
                                if !letter.body.isEmpty {
                                    Text(letter.body).padding(.horizontal, 14).padding(.vertical, 10)
                                        .foregroundStyle(mine ? Ink.onAccent : Ink.text)
                                        .background(mine ? Ink.lilac : Ink.panel, in: UnevenRoundedRectangle(
                                            topLeadingRadius: 17, bottomLeadingRadius: mine ? 17 : 5,
                                            bottomTrailingRadius: mine ? 5 : 17, topTrailingRadius: 17))
                                }
                                ViewThatFits(in: .horizontal) {
                                    HStack(spacing: 8) { messageFooter(letter, mine: mine) }
                                    VStack(alignment: .leading, spacing: 0) { messageFooter(letter, mine: mine) }
                                }
                            }.frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading).id(letter.id)
                        }
                    } else { EmptyMessage(title: "Conversation unavailable", detail: "This profile is no longer available to your account.") }
                }
                .onChange(of: letters.last?.id, initial: true) { _, last in
                    if let last { scroll.scrollTo(last, anchor: .bottom) }
                }
            }
            if host != nil {
                VStack(alignment: .leading, spacing: 2) {
                    if expanded {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 2) {
                                MediaPickerActions(movies: true) { picked = $0 }
                                FlowChoices {
                                    ActionLink("Quick replies") { phrases.toggle(); emoji = false }
                                    ActionLink("Emoji") { emoji.toggle(); phrases = false }
                                }
                                if phrases || emoji {
                                    FlowChoices {
                                        ForEach(phrases ? ["What are you listening to?", "See you in the room.", "Thanks for the recommendation!"] : ["🎧", "🎵", "💛", "👏", "😊", "✨"], id: \.self) { value in
                                            ActionLink(value) { draft += (draft.isEmpty ? "" : " ") + value }
                                        }
                                    }
                                }
                            }
                        }.frame(maxHeight: 165)
                    }
                    if let picked {
                        MediaArtwork(url: picked.poster ?? picked.file, plate: "Sleeve-tape", fit: true).frame(height: 56)
                        HStack { Text(picked.kind == .movie ? "Clip attached" : "Photo attached").hint(); ActionLink("Remove") { self.picked = nil } }
                    }
                    HStack {
                        GlyphButton(name: "plus", label: "Attachments and quick phrases") { expanded.toggle() }
                        TextField("Message", text: Binding(get: { draft }, set: { draft = String($0.prefix(2000)) }), axis: .vertical).lineLimit(1...4).focused($composing).entryStyle()
                        Button(sending ? "Saving…" : "Send") { send() }
                            .buttonStyle(ConsoleButton()).disabled(sending || (draft.trimmed.isEmpty && picked == nil))
                    }
                }.disabled(sending).pageMargins().padding(.vertical, 4)
                    .padding(.bottom, 10).background(Ink.ground)
            }
        }
        .onAppear {
            openedBy = library.actorID
            draft = library.mine.drafts[peer] ?? ""
            incoming = true
            markRead(letters)
        }
        .onChange(of: letters.map(\.id)) { _, _ in markRead(library.visibleLetters(with: peer)) }
        .task(id: draft) {
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            persistDraft()
        }
        .onChange(of: phase) { _, next in if next == .background { persistDraft() } }
        .onDisappear { persistDraft(); incoming = false; writer?.cancel(); playback.stop() }
        .studioSheet(isPresented: $chatOptions, onDismiss: {
            switch nextOption {
            case .report: reporting = .conversation(peer)
            case .block: blocking = true
            case nil: break
            }
            nextOption = nil
        }) {
            Page("Conversation options") {
                Text("\(letters.count) messages · \(letters.filter { $0.attachment != nil }.count) attachments").hint()
                RowAction(title: "Report conversation") { select(.report) }
                RowAction(title: "Block person") { select(.block) }
            }.presentationDetents([.medium, .large])
        }
        .studioSheet(item: $reporting) { ReportPanel(target: $0) }
        .studioSheet(isPresented: $blocking) { BlockPerson(id: peer) }
    }

    @ViewBuilder private func messageFooter(_ letter: DeskLetter, mine: Bool) -> some View {
        Text(letter.sent.formatted(date: .abbreviated, time: .shortened))
            .font(.caption2).foregroundStyle(Ink.subtle)
        if !mine {
            Button { reporting = .message(letter.id) } label: {
                Text("Report").font(.caption.weight(.medium)).foregroundStyle(Ink.link)
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(PaperPress())
                .accessibilityLabel("Report message")
        }
    }

    private enum ChatOption { case report, block }
    @State private var nextOption: ChatOption?

    private func select(_ option: ChatOption) {
        nextOption = option
        chatOptions = false
    }

    private func persistDraft() {
        guard incoming, openedBy == library.actorID, !library.hasBlock(peer) else { return }
        let value: String? = draft.isEmpty ? nil : String(draft.prefix(2000))
        if library.mine.drafts[peer] != value { library.edit { $0.drafts[peer] = value } }
    }

    private func markRead(_ letters: [DeskLetter]) {
        let new = letters.filter { $0.to == library.actorID && !library.mine.lettersRead.contains($0.id) }.map(\.id)
        if !new.isEmpty { library.edit { $0.lettersRead.formUnion(new) } }
    }
    private func send() {
        guard !sending, let openedBy, openedBy == library.actorID else { return }
        let text = draft
        guard !text.trimmed.isEmpty || picked != nil else { return }
        guard nav.requestContact(.message, with: peer, in: library) else {
            composing = false
            persistDraft()
            return
        }
        sending = true
        writer = Task {
            guard !Task.isCancelled, openedBy == library.actorID else { sending = false; return }
            let ok: Bool
            if let picked { ok = await library.attach(picked) { library.send(to: peer, text: text, attachment: $0) } }
            else { ok = library.send(to: peer, text: text, attachment: nil) }
            sending = false
            if ok { draft = ""; picked = nil; expanded = false }
        }
    }
}
