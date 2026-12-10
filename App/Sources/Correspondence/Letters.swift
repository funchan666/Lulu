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
            let searchLayout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: 8))
            searchLayout {
                HStack(spacing: 8) {
                    Glyph(name: "search", size: 18).foregroundStyle(Ink.subtle)
                    TextField(section == "Messages" ? "Search conversations" : "Search connections", text: $query)
                }.entryStyle()
                ActionLink("Activity" + (unread > 0 ? " (\(unread))" : "")) { nav.push(.notices) }
            }
            HStack {
                ChoiceStrip(options: ["Messages", "People"], choice: $section)
                if section == "Messages" && (!peers.isEmpty || managing) {
                    ActionLink(managing ? "Done" : "Manage") { managing.toggle(); chosen = []; confirming = false }
                }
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
            if peers.isEmpty { emptyInbox(people) }
            ForEach(peers, id: \.0.id) { host, last in
                Button {
                    if managing {
                        if !chosen.insert(host.id).inserted { chosen.remove(host.id) }; confirming = false
                    } else { nav.push(.chat(host.id)) }
                } label: {
                    HStack(spacing: 12) {
                        if managing { Text(chosen.contains(host.id) ? "Selected" : "Select").font(.caption).foregroundStyle(Ink.accent) }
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
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: typeSize.isAccessibilitySize ? 2 : 4), spacing: 10) {
                shortcut("search", "Find people", .search, color: Ink.selected)
                shortcut("rooms", "Rankings", .rankings, color: Ink.accent)
                shortcut("radio", "News", .bulletin("index"), color: Ink.coral)
                shortcut("save", "Album", .album, color: Ink.selected)
            }.padding(.vertical, 4)
            RowAction(title: "Connections", detail: "\(friends.count) mutual") { nav.push(.relations("Friends")) }
            if !friends.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 15) {
                        ForEach(friends) { person in
                            Button { nav.push(.chat(person.id)) } label: {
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
    @ViewBuilder private func emptyInbox(_ people: [HostCard]) -> some View {
        if query.trimmed.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 14) {
                    Glyph(name: "messages", size: 36)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Start a conversation").font(.system(.title3, design: .rounded).bold())
                        Text("Visit a profile to write your first message.")
                            .font(.subheadline).foregroundStyle(Ink.subtle)
                    }
                }
                Button("Find people") { nav.push(.search) }.buttonStyle(ConsoleButton())
            }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
                .paperCard(fill: Ink.selected, edge: .clear)
            let suggested = people.filter { $0.id != library.actorID && !library.hasBlock($0.id) }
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
        } else {
            EmptyMessage(title: "No matches", detail: "Try another name or a word from a message.")
            ActionLink("Clear search") { query = "" }
        }
    }

    private func shortcut(_ icon: String, _ title: String, _ page: DeskPage, color: Color) -> some View {
        Button { nav.push(page) } label: {
            VStack(spacing: 7) {
                Glyph(name: icon, size: 23).frame(width: 47, height: 47)
                    .foregroundStyle(Ink.onAccent).background(color, in: RoundedRectangle(cornerRadius: 15))
                Text(title).font(.caption.weight(.medium))
            }
                .foregroundStyle(Ink.text).frame(maxWidth: .infinity, minHeight: 52)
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
            if events.isEmpty { EmptyMessage(title: "Nothing new", detail: "Your studio check-ins and local follow activity appear here.") }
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
                VStack(alignment: .leading, spacing: 5) {
                    Text(event.text).font(event.read ? .body : .headline)
                    Text(event.date.formatted(date: .abbreviated, time: .shortened)).hint()
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain)
                Divider().overlay(Ink.rule)
            }
        }
    }
}

enum CallKind: String, Identifiable {
    case voice, video
    var id: String { rawValue }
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
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var chatOptions = false
    @State private var expanded = false
    @State private var phrases = false
    @State private var emoji = false
    @State private var reporting: ReportTarget?
    @State private var blocking = false
    @State private var sending = false
    @State private var call: CallKind?
    @EnvironmentObject private var playback: PlaybackDesk
    @Environment(\.scenePhase) private var phase
    var body: some View {
        let host = library.host(peer, in: lineup.list)
        let letters = library.visibleLetters(with: peer)
        VStack(spacing: 0) {
            ScrollViewReader { scroll in
                Page(host?.name ?? "Conversation") {
                    if let host {
                        Button { nav.push(.host(peer)) } label: {
                            Text(host.name).font(.headline).lineLimit(2).frame(minHeight: 44)
                        }.buttonStyle(PaperPress()).accessibilityHint("Open profile")
                        Spacer(minLength: 4)
                        if library.mutual(peer) && !typeSize.isAccessibilitySize {
                            ActionLink("Video call") { begin(.video) }
                        }
                        ActionLink("Options") { chatOptions = true }
                    }
                } content: {
                    if host != nil {
                        if !library.mutual(peer) {
                            Text("Follow each other to send messages. You can write a draft here.").hint()
                        }
                        if letters.isEmpty { EmptyMessage(title: "Start a conversation", detail: "Write a note below. Your unsent text stays in this chat.") }
                        ForEach(letters) { letter in
                            let mine = letter.from == library.actorID
                            VStack(alignment: mine ? .trailing : .leading, spacing: 4) {
                                if let media = letter.attachment { PrivateMedia(attachment: media, height: 170) }
                                if !letter.body.isEmpty {
                                    Text(letter.body).padding(.horizontal, 14).padding(.vertical, 10)
                                        .foregroundStyle(mine ? Ink.onAccent : Ink.text)
                                        .background(mine ? Ink.lilac : Ink.panel, in: RoundedRectangle(cornerRadius: 16))
                                }
                                Text(letter.sent.formatted(date: .abbreviated, time: .shortened)).font(.caption2).foregroundStyle(Ink.subtle)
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
                        TextField("Message", text: Binding(get: { draft }, set: { draft = String($0.prefix(2000)) }), axis: .vertical).lineLimit(1...4).entryStyle()
                        Button(sending ? "Saving…" : "Send") { send() }
                            .buttonStyle(ConsoleButton()).disabled(sending || !library.mutual(peer) || (draft.trimmed.isEmpty && picked == nil))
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
            case .voice: begin(.voice)
            case .video: begin(.video)
            case .report: reporting = .conversation(peer)
            case .block: blocking = true
            case nil: break
            }
            nextOption = nil
        }) {
            Page("Conversation options") {
                SectionName("Call preparation")
                Text(library.mutual(peer) ? "Check your microphone or preview your camera in a local waiting room." : "Follow each other to open the call waiting room.").hint()
                RowAction(title: "Voice call", detail: "Microphone") { select(.voice) }.disabled(!library.mutual(peer))
                RowAction(title: "Video call", detail: "Camera preview") { select(.video) }.disabled(!library.mutual(peer))
                Text("\(letters.count) messages · \(letters.filter { $0.attachment != nil }.count) attachments · \((library.mine.callAttempts ?? []).filter { $0.peer == peer }.count) call preparations").hint()
                ActionLink("Report conversation") { select(.report) }
                ActionLink("Block person") { select(.block) }
            }.presentationDetents([.medium, .large])
        }
        .studioSheet(item: $call) { kind in WaitingCall(peer: peer, kind: kind) }
        .studioSheet(item: $reporting) { ReportPanel(target: $0) }
        .studioSheet(isPresented: $blocking) { BlockPerson(id: peer) }
    }

    private enum ChatOption { case voice, video, report, block }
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
    private func begin(_ kind: CallKind) {
        guard library.mutual(peer) else { library.notice = "Calls require two listeners who follow each other."; return }
        playback.stop(); call = kind
    }
    private func send() {
        guard !sending else { return }
        guard library.mutual(peer) else { library.notice = "Both listeners must follow each other. Your draft is saved."; return }
        let text = draft
        guard !text.trimmed.isEmpty || picked != nil else { return }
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
